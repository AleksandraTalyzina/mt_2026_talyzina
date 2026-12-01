# Cvičenie 9 – Lokálne dáta (Počasie s pamäťou)

Aplikácia **Počasie** z cvičenia 7 (Open-Meteo – zoznam miest, vyhľadanie, detail, obnova potiahnutím
aj automaticky) rozšírená o lokálne dáta z cvičenia 9. Po reštarte zostanú:

- **moje mestá a ich poradie** – SQLite (`sqflite`) cez rozhranie `CityRepository`,
- **nastavenia** (°C/°F, interval obnovy) – `shared_preferences` (`SharedPreferencesAsync`),
- **posledné počasie** – tabuľka `weather_cache` v tej istej databáze.

Bez siete sa zobrazia uložené dáta s pásikom *Offline – data from 14:32*, po návrate siete
(`connectivity_plus`) sa počasie obnoví samo.

Projekt: [`weather_lab/`](weather_lab/) · screenshoty: [`screenshots/`](screenshots/)

## Spustenie

```bash
cd cvicenia/cv9/weather_lab
flutter pub get
flutter run                 # Android emulátor / Windows
flutter test                # 12 testov (widget + SQLite)
flutter test integration_test/app_test.dart -d windows --dart-define=SHOT_DIR=<abs. cesta>/screenshots
```

Na Windows/Linux nemá `sqflite` plugin, preto `main()` pred otvorením databázy prepne
`databaseFactory` na `databaseFactoryFfi` (`sqflite_common_ffi`) – presne podľa slajdu „Krok 1“.

## Súbory v `lib/`

| Súbor | Obsah | Z cvičenia |
|---|---|---|
| `models.dart` | `City` (+ `id`, `copyWith`, `fromMap`/`toMap`), `CurrentWeather` (+ `toJson`), `CachedWeather`, `defaultCities` | 7 + 9 |
| `weather_api.dart` | `OpenMeteoApi` – jediné miesto s URL a JSON, timeout 10 s, `ApiException` | 7 |
| `weather_ui.dart` | `describeWeather` (kódy WMO), `formatTemperature` (°C/°F iba pri zobrazení), `ErrorView`, `OfflineBanner` | 7 + 9 |
| `settings_store.dart` | `Settings`, `SettingsStore` (`SharedPreferencesAsync`, chýbajúci kľúč → `??` predvolená hodnota) | 9 |
| `settings_page.dart` | prepínač Fahrenheit, `SegmentedButton` Off / 30 s / 1 min / 5 min; vráti upravenú kópiu cez `Navigator.pop` | 9 |
| `city_repository.dart` | rozhranie `CityRepository` + `InMemoryCityRepository` (na testy) | 9 |
| `app_database.dart` | `openAppDatabase()` – tabuľky `cities`, `weather_cache`, `PRAGMA foreign_keys = ON`, predvolené mestá cez `batch` | 9 |
| `sqlite_city_repository.dart` | `SqliteCityRepository` – `whereArgs`, poradie v transakcii | 9 |
| `weather_cache.dart` | rozhranie `WeatherCache`, `SqliteWeatherCache` (`ConflictAlgorithm.replace`), `InMemoryWeatherCache` | 9 |
| `cities_page.dart` | zoznam: najprv lokálne dáta, potom sieť; presun, odstránenie, offline pásik, odpočet obnovy | 7 + 9 |
| `search_page.dart` | vyhľadanie mesta (`TextField` v `AppBar`, aj prázdny výsledok) | 7 |
| `city_detail_page.dart` | detail mesta, *Add to my cities*; ukáže aj počasie z cache, keď sieť nejde | 7 + 9 |
| `main.dart` | FFI na desktope, načítanie nastavení, otvorenie DB, **jeden riadok** rozhoduje SQLite vs. pamäť | 9 |

Ďalej: `android/app/src/main/AndroidManifest.xml` – povolenie `INTERNET`,
`macos/Runner/*.entitlements` – `com.apple.security.network.client`.

## Ako to funguje

**Štart (`_start`)** – `cities.getAll()` a `cache.loadAll()` → zoznam sa zobrazí hneď z disku,
potom `_refresh()` stiahne čerstvé počasie (`Future.wait`, súbežne) a každé uloží do cache.
Namiesto `FutureBuilder` má obrazovka vlastný stav: `_cities`, `_weather`, `_loading`, `_offline`.

**Chyba siete** – `ApiException` → `_offline = true`, staré počasie ostane:
- je niečo v cache → pásik *Offline – data from HH:mm* (čas najstaršieho zobrazeného údaja) + *Retry*,
- cache je prázdna → `ErrorView` s *Retry*.

**Návrat siete** – `Connectivity().onConnectivityChanged` sa v `main()` premení na `Stream<bool>`;
`CitiesPage` pri `online && _offline` zavolá `_refresh()`. Hlavný signál je ale chyba požiadavky –
Wi-Fi ešte neznamená internet.

**Pridanie** – Search → Detail → *Add to my cities* → `cities.add(city)` vráti mesto s `id` z databázy,
potom `mounted` a stiahne sa počasie iba pre nové mesto. Duplicitné mesto sa nepridá (SnackBar).

**Presun / odstránenie** – `ReorderableListView.builder` + `Dismissible` s kľúčom `ValueKey(city.id)`
(id z databázy, nie index). Presun dlhým podržaním (mobil) alebo úchytom vpravo (desktop),
odstránenie potiahnutím doľava. Najprv sa zmení UI, potom disk (`saveOrder` v transakcii).
Zmazanie mesta zmaže aj jeho riadok v `weather_cache` (`ON DELETE CASCADE`).

**Automatická obnova** – `Stream.periodic` každú sekundu znižuje odpočet (*Next refresh in 45 s*),
interval je z nastavení (0 = vypnuté), subscription sa zruší v `dispose()`. Počas obnovy sa druhá
nespustí (`_refreshing`).

### Odchýlky od slajdov

- `ReorderableListView.onReorder` je vo Flutteri 3.47 *deprecated* → použitý `onReorderItem`,
  ktorý `newIndex` upraví sám, preto v `_move` chýba `if (newIndex > oldIndex) newIndex--;`.
- Predvolené úchyty sú vypnuté (`buildDefaultDragHandles: false`), aby sa na desktope neprekrývali
  s teplotou – úchyt je vlastná ikona v `WeatherTile`, dlhé podržanie funguje všade.
- `SettingsPage` vracia nastavenia cez `PopScope` – funguje šípka späť aj systémové „späť“.
- `OpenMeteoApi` zmení aj neočakávaný JSON (`FormatException`) na `ApiException`, takže obrazovky
  riešia iba jeden typ chyby.

## Testy

| Súbor | Čo overuje |
|---|---|
| `test/widget_test.dart` (8) | falošný server (`MockClient`), `InMemoryCityRepository`, `InMemoryWeatherCache`: zoznam, uloženie do cache, offline pásik + návrat siete, `ErrorView` bez cache, °F, odstránenie potiahnutím, pridanie cez vyhľadanie, nastavenia sa vrátia a uložia |
| `test/database_test.dart` (4) | skutočné SQLite cez FFI: predvolené mestá, pridanie/odstránenie/poradie prežije zatvorenie a znovuotvorenie súboru („reštart“), cache = jeden riadok na mesto, `ON DELETE CASCADE` |
| `integration_test/app_test.dart` | skutočná aplikácia na Windows (SQLite súbor, `shared_preferences`, Open-Meteo), uloží screenshoty |

Výsledok: `flutter analyze` bez chýb, `flutter test` 12/12, integračný test na Windows prešiel.

## Screenshoty

Desktop nemá `flutter screenshot` ani režim lietadlo, preto ich robí integračný test
(rozmer telefónu 400 × 860). Režim lietadlo simuluje HTTP klient, ktorý vyhodí `ClientException`,
„reštart“ = zatvorenie databázy, nové otvorenie toho istého súboru a nové načítanie nastavení.

| Súbor | Stav |
|---|---|
| `01_zoznam.png` | prvé spustenie – predvolené mestá z databázy, počasie zo servera |
| `02_detail.png` | detail Trnavy |
| `03_hladanie.png` | vyhľadanie „Presov“ |
| `04_presun.png` | Prešov pridaný a presunutý na začiatok |
| `05_odstranenie.png` | Košice počas potiahnutia doľava |
| `06_nastavenia.png` | Fahrenheit + obnova každých 30 s |
| `07_po_restarte.png` | po reštarte: poradie, °F aj interval 30 s zostali |
| `08_offline_cache.png` | štart bez siete – počasie z cache, pásik s časom |
| `09_siet_spat.png` | sieť späť → obnova sama, pásik zmizol |
| `10_offline_bez_cache.png` | bez siete a bez cache → `ErrorView` s *Retry* |

## Experimenty (slajd 13) – čo by sa malo stať

| Experiment | Vysvetlenie |
|---|---|
| bez `await` pred `saveOrder` + hneď reštart | UI sa zmení hneď, zápis beží na pozadí. Zvyčajne sa stihne (ms), ale nie je to zaručené – keď sa aplikácia ukončí skôr, ako transakcia skončí, poradie sa neuloží. Chyba zápisu by navyše nebola zachytená. |
| `openAppDatabase()` v `build()` | volá sa pri každom prekreslení (každú sekundu kvôli odpočtu). `sqflite` vráti pre tú istú cestu ten istý otvorený objekt, ale každé volanie je asynchrónne a `build()` naň nemôže čakať → zbytočná práca, blikanie. Otvára sa raz v `main()`. |
| nový stĺpec v `CREATE TABLE`, `version: 1` | `onCreate` beží iba vtedy, keď súbor databázy ešte neexistuje → stará tabuľka nemá stĺpec → `no such column`. Riešenie: `version: 2` + `onUpgrade` s `ALTER TABLE` (migrácia). |
| odinštalovať a nainštalovať | dáta sú v privátnom priečinku aplikácie → zmiznú mestá aj nastavenia, vrátia sa predvolené mestá. (Android *Auto Backup* ich môže pri inštalácii z obchodu obnoviť.) |
| lietadlo → spustiť → zapnúť sieť | pásik s časom poslednej aktualizácie z cache, po zapnutí siete `connectivity_plus` pošle zmenu a počasie sa obnoví samo (`08`, `09`). |
| bez `PRAGMA foreign_keys = ON` | SQLite cudzie kľúče predvolene nekontroluje → po zmazaní mesta ostane v `weather_cache` „osirelý“ riadok. |
| `jsonEncode` celého zoznamu do `shared_preferences` | funguje, ale pri každej zmene sa prepíše celý zoznam, nedá sa v ňom hľadať ani triediť, nie sú transakcie ani vzťahy (cache) a celý súbor sa číta do pamäti – je určený na malé hodnoty. |
| kde je `weather.db` | `main()` vypíše `Database: …`. Android: `/data/data/com.example.weather_lab/databases/weather.db` (Device Explorer). Windows (FFI): `.dart_tool/sqflite_common_ffi/databases/weather.db` v pracovnom priečinku. Otvoriť v *DB Browser for SQLite*. |

## Použitie AI

Nástroj: Claude Code (VS Code). Prompt: *„treba spravit cv9, vraj je spojene s cv7 tak prikladam“*
+ PDF slajdy cvičení 7 a 9. AI vytvorila projekt, kód podľa slajdov, testy, integračný test so
screenshotmi a tento popis; výsledky boli overené spustením testov a pozretím screenshotov.
