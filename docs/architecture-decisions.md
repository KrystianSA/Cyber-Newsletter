# Decyzje architektoniczne

## Spis treści

| ID | Tytuł | Status | Data |
|---|---|---|---|
| [ADR-001](#adr-001-testy-integracyjne-na-osobnej-bazie) | Testy integracyjne na osobnej bazie | zaakceptowana | 2026-10-19 |
| [ADR-002](#adr-002-własny-job-zbiorczy-w-ci-zamiast-zewnętrznej-akcji) | Własny job zbiorczy w CI zamiast zewnętrznej akcji | zaakceptowana | 2026-11-04 |
| [ADR-003](#adr-003-ruleset-na-main) | Ruleset na `main` | zaakceptowana | 2026-11-06 |
| [ADR-004](#adr-004-terraform-state--bootstrap-z-lokalnym-stanem-remote-state-w-platform) | Terraform state — bootstrap z lokalnym stanem, remote state w platform | zaakceptowana | 2026-11-14 |
| [ADR-005](#adr-005-container-registry-przez-azapi-preview-api-ze-względu-na-dnl-scope) | Container Registry przez AzAPI (preview API) ze względu na DNL scope | zaakceptowana | 2026-11-18 |

## ADR-001: Testy integracyjne na osobnej bazie

- **Status:** zaakceptowana
- **Data:** 2026-10-19 (testy: `816044f`; wstrzykiwanie bazy przez `create_app`: `105c7c5`, 2026-10-31)

### Kontekst

API zapisuje adresy e-mail w PostgreSQL i polega na zachowaniu bazy: unikalność (`UNIQUE`) rozróżnia wielkość liter, a duplikat kończy się `IntegrityError` obsłużonym w kodzie. Testy muszą to sprawdzać, ale nie mogą dotykać bazy deweloperskiej, bo fixture czyści tabelę (`TRUNCATE`) przed każdym testem.

### Decyzja

Testy API to testy integracyjne na prawdziwym Postgresie:

- osobna usługa `test-db` w `docker-compose.yml` (profil `test`, `127.0.0.1:5433`, dane w tmpfs, więc każde uruchomienie startuje z czystą bazą),
- adres bazy z wymaganej zmiennej `TEST_DATABASE_URL` (bez wartości domyślnej w kodzie),
- bezpiecznik: fixture `test_db` przerywa sesję (`pytest.exit`), jeśli nazwa bazy nie kończy się na `_test`,
- baza testowa trafia do aplikacji przez `create_app(connector)`, więc testy nigdy nie importują `app/main.py` ani produkcyjnego połączenia,
- w CI baza pochodzi z `services:` joba `backend-integration-test` (port 5433).

### Konsekwencje

- Testy sprawdzają realne zachowanie bazy i ograniczeń, nie jej atrapę.
- Lokalnie wymagany jest Docker i uruchomiona `test-db`; testy są wolniejsze niż z mockami.
- Błędna konfiguracja (zła nazwa bazy) zatrzymuje testy, zamiast kasować dane.

**Odrzucone alternatywy:**

- *SQLite w pamięci* — inna semantyka (m.in. rozróżnianie wielkości liter w `UNIQUE`, obsługa `IntegrityError`), więc testy mogłyby przechodzić tam, gdzie produkcja zawiedzie.
- *Mocki sesji SQLAlchemy* — nie sprawdzają prawdziwego SQL ani ograniczeń bazy; test potwierdzałby tylko, że kod wywołuje mock.
- *Baza deweloperska do testów* — `TRUNCATE` przed każdym testem kasowałby dane deweloperskie.

## ADR-002: Własny job zbiorczy w CI zamiast zewnętrznej akcji

- **Status:** zaakceptowana
- **Data:** 2026-11-04 (commit `f1717a1`)

### Kontekst

Workflow `ci.yml` ma kilka jobów (`frontend-linting`, `build-frontend`, `backend-linting`, `backend-integration-test`). Reguła ochrony gałęzi wymaga podania nazw checków, które muszą przejść. Wymieniać wszystkie joby osobno jest niewygodnie: każda zmiana listy jobów wymagałaby zmiany ustawień w GitHubie. Do tego pominięty (`skipped`) job nie powinien być traktowany jako sukces.

### Decyzja

Własny job `all-tests-check` w `ci.yml`:

- `needs` wskazuje wszystkie pozostałe joby,
- `if: always()`, żeby job uruchamiał się także wtedy, gdy któryś z poprzednich zawiedzie,
- krok kończy się błędem, gdy którykolwiek z jobów ma wynik `failure`, `cancelled` lub `skipped`.

Jako jedyny wymagany check w rulesecie służy ten job (patrz ADR-003).

### Konsekwencje

- Jedna stabilna nazwa checka do wymagania; ustawienia w GitHubie nie zmieniają się przy dodaniu jobu.
- Brak dodatkowej zależności od zewnętrznego kodu w pipeline (mniejsze ryzyko łańcucha dostaw).
- Trzeba pamiętać o dopisaniu każdego nowego joba do `needs`; inaczej nie będzie objęty bramką.

**Odrzucone alternatywy:**

- *Gotowa akcja zewnętrzna z Marketplace, która robi to samo* — dodaje zależność od cudzego kodu, a logika jest na tyle prosta (kilka linii), że łatwiej utrzymać ją we własnym workflow.
- *Wymaganie w rulesecie każdego joba osobno* — każda zmiana nazw lub listy jobów wymaga zmian poza repozytorium.

## ADR-003: Ruleset na `main`

- **Status:** zaakceptowana
- **Data:** 2026-11-06 (data spisania decyzji; ustawienie jest w GitHubie, nie w repozytorium)

### Kontekst

Gałąź `main` jest wersją, z której powstają obrazy i do której odnosi się CI (push i pull request na `main`). Bez ochrony błąd lub wypchnięcie bez przejścia CI trafiają od razu na `main`.

### Decyzja

Ruleset na `main` wymaga:

- zmian przez pull request (brak bezpośrednich pushy),
- przejścia statusu `all-tests-check` (patrz ADR-002).

### Konsekwencje

- Każda zmiana na `main` przechodzi przez CI, a widoczny wynik to jeden check.
- Dotyczy to także właściciela repozytorium: nawet drobne poprawki idą przez PR.
- Reguła zależy od nazwy checka z ADR-002; zmiana nazwy joba wymaga aktualizacji rulesetu.
- Konfiguracja żyje w ustawieniach GitHuba, a nie w repozytorium, więc ten wpis jest jej jedynym zapisem w kodzie projektu. Zmiana rulesetu wymaga nowego wpisu z odwołaniem do tego.

**Odrzucone alternatywy:**

- *Praca bezpośrednio na `main` bez ochrony* — brak gwarancji, że zmiany przeszły testy.
- *Wymaganie w rulesecie każdego joba osobno* — patrz ADR-002.

## ADR-004: Terraform state — bootstrap z lokalnym stanem, remote state w platform

- **Status:** zaakceptowana
- **Data:** 2026-11-14 (commit: `<HASH>`)

### Kontekst

Infrastruktura Azure jest podzielona na dwa niezależne root moduły: `infra/bootstrap` (resource group, Storage Account i kontener na stan) oraz `infra/platform` (ACR, AKS itd.). Zdalny stan ma leżeć w Azure Storage Account, ale to konto musi najpierw ktoś utworzyć. Powstaje problem jajka i kury: do utworzenia konta potrzebny jest stan, a stan ma leżeć w tym koncie.

### Decyzja

- `infra/bootstrap` używa lokalnego backendu (plik `terraform.tfstate`, niewersjonowany w gicie dzięki regule `*.tfstate` w `.gitignore`). To przerywa pętlę.
- `infra/platform` używa zdalnego backendu `azurerm` wskazującego na konto utworzone przez bootstrap, z uwierzytelnianiem przez Entra ID (rola `Storage Blob Data Contributor`), bez kluczy dostępu do konta (`shared_access_key_enabled = false`).
- Blok `backend` nie przyjmuje zmiennych, więc nazwy zasobów backendu są podane wprost w `platform`.
- Stan bootstrap świadomie nie jest migrowany do remote. Bootstrap jest punktem startowym, który da się uruchomić na pustej subskrypcji.
- Storage Account: brak publicznego dostępu do blobów, wymuszony TLS, wersjonowanie blobów i soft delete. Na resource group blokada `CanNotDelete`.
- `terraform destroy` wolno uruchamiać tylko w `platform`, nigdy w `bootstrap` (skasowałby konto trzymające stan `platform`).
- Tożsamości: lokalnie `az login`; w CI workload identity federation (OIDC), opisana w osobnym wpisie.

### Konsekwencje

- Lokalny plik stanu bootstrap nie jest w repozytorium i nie ma kopii zapasowej. Jego utrata nie usuwa zasobów w Azure, ale Terraform przestaje o nich „pamiętać"; odzyskanie wymaga `terraform import` albo odbudowy (przy kilku zasobach koszt niewielki). Ryzyko świadomie zaakceptowane.
- Osoba odtwarzająca infrastrukturę zaczyna od bootstrap i dostaje własne zasoby; nazwa Storage Account jest globalnie unikalna, więc sufiks musi być zmienną do podmiany.
- Dostęp do stanu wymaga roli RBAC na koncie; samo `Owner`/`Contributor` na subskrypcji nie wystarcza.
- Blokada `CanNotDelete` utrudnia też zamierzone usunięcie bootstrap: najpierw trzeba zdjąć lock ręcznie.

**Odrzucone alternatywy:**

- *Migracja stanu bootstrap do remote (`init -migrate-state`)* — dałaby wersjonowanie stanu, ale bootstrap zacząłby zależeć od zasobów, które sam tworzy, i nie dałoby się go uruchomić na pustej subskrypcji.

## ADR-005: Container Registry przez AzAPI (preview API) ze względu na DNL scope

- **Status:** zaakceptowana
- **Data:** 2026-11-18 (commit: `<HASH>`)

### Kontekst

ACR ma ustawienie „domain name label (DNL) scope", które chroni przed przejęciem subdomeny (subdomain takeover): adres rejestru dostaje hash zależny od wybranego zakresu (u nas `ResourceGroupReuse`), więc obca osoba nie przejmie adresu bez dostępu do tego zakresu.

Provider `azurerm` (`~> 5.14.0`) w momencie decyzji nie udostępnia tego ustawienia dla `azurerm_container_registry` (nie znaleziono odpowiedniego argumentu). Wersja API `2025-11-01` nie zawiera tej właściwości w schemacie wbudowanym w `azapi` 2.13.0 (walidacja schematu zgłasza, że właściwość nie jest oczekiwana). Właściwość działa w wersji `2026-03-01-preview`.

### Decyzja

- Cały rejestr (zasób `Microsoft.ContainerRegistry/registries`) jest tworzony przez `azapi_resource` w wersji API `2026-03-01-preview`, z `autoGeneratedDomainNameLabelScope = ResourceGroupReuse`, SKU `Basic` i `adminUserEnabled = false` (uwierzytelnianie tożsamościami, nie hasłem administratora; role `AcrPush`/`AcrPull` w osobnym wpisie).
- Reszta infrastruktury zostaje w `azurerm`; `azapi` jest używany tylko tam, gdzie `azurerm` nie ma potrzebnej właściwości.
- Provider `azapi` przypięty do `~> 2.13.0`, wersja API przypięta w polu `type`, walidacja schematu zostaje włączona.
- Zasób jest tworzony od razu przez `azapi`, a nie przez `azurerm` z późniejszą aktualizacją.

### Konsekwencje

- Wersja API w statusie preview nie ma gwarancji stabilności: kształt właściwości może się zmienić, a wersja może zostać wycofana. Ryzyko ograniczone: jeden zasób, środowisko dev, rejestr można zniszczyć i odtworzyć.
- Warunek powrotu: gdy właściwość pojawi się w stabilnej wersji API albo w `azurerm`, przenieść rejestr na stabilne rozwiązanie. Przy zmianie wersji API dokładnie przeczytać plan (czy nie chce odtwarzać rejestru).
- Adres rejestru zawiera hash, więc nie wolno go wpisywać na sztywno w pipeline ani manifestach; trzeba go pobierać z outputu Terraforma (w `azapi` wymaga to `response_export_values`).
- Poprawność ustawienia sprawdza się po utworzeniu: adres rejestru (login server) ma mieć hash w nazwie. Samo przejście walidacji nie wystarcza, bo Azure potrafi po cichu ignorować nieznane właściwości.
- Dochodzi drugi provider (`azapi`) i jego wpis w `.terraform.lock.hcl`; `azapi` waliduje ciało zasobu mniej szczegółowo niż `azurerm`.

**Odrzucone alternatywy:**

- *`azurerm_container_registry` bez DNL scope (stabilne API)* — odroczone ustawienie, brak ochrony przed przejęciem subdomeny; odrzucone, bo to cecha bezpieczeństwa, na której zależało.
- *`azurerm_container_registry` + `azapi_update_resource`* — dwa providery zarządzają jednym zasobem (ryzyko dryfu); dodatkowo DNL scope prawdopodobnie da się ustawić tylko przy tworzeniu rejestru (niezweryfikowane w dokumentacji).
- *Wyłączenie walidacji schematu (`schema_validation_enabled = false`) na starszej wersji API* — traci się siatkę bezpieczeństwa, a nieznana właściwość mogłaby zostać po cichu zignorowana.
