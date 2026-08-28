# Sanly Massage

Massaj salony üçin wagt hasaplaýan we töleg çykarýan programma.
Flutter — Windows, Android, iOS.

Her salon üçin aýratyn gurnalýar: öz kompýuterinde öz bazasy bilen.
Salonlaryň arasynda maglumat paýlaşylmaýar.

## Mümkinçilikler

- **Otaglar** — sagatlyk baha, birnäçe müşderi bir otagda (baha bölünýär)
- **Müşderiler** — skidka göterimi, telefon
- **Işgärler** — dereje (A / B / C), telefon
- **Bron** — güne görä şkala, gabat gelme gadagan, 30 minut öňünden duýduryş
- **Hasabat** — gün / hepde / aý boýunça girdeji we taryh
- **Çek çap** — Bluetooth termo printer
- Diller: türkmen, rus, iňlis. Tema: ýagty / garaňky / ulgam.

## Maglumat gory

Iki çeşme bar, [`lib/data/data_source.dart`](lib/data/data_source.dart)
faýlyndaky bir setir bilen çalyşylýar:

```dart
static const DataSource current = DataSource.postgres;  // ýa-da DataSource.isar
```

| Çeşme | Nirede | Haçan |
|---|---|---|
| `isar` | enjamyň özünde, faýlda | internetsiz işleýär, sazlama gerek däl |
| `postgres` | kompýuterdäki PostgreSQL | telefon we kassa bir maglumat bilen işleýär |

Ekranlar we providerler ikisinde-de birmeňzeş — repository interfeýsleri deň.

## Gurnamak

### 1. PostgreSQL

18-nji wersiýany gurnaň (`postgres` ulanyjysynyň parolyny ýatda saklaň),
soňra baza we ulanyjy dörediň:

```sql
CREATE DATABASE massage WITH ENCODING 'UTF8';
CREATE USER massage_app WITH PASSWORD 'parol';
GRANT ALL PRIVILEGES ON DATABASE massage TO massage_app;
```

Shemany ulanyň:

```
psql -U postgres -d massage -f db/schema.sql
```

Birikme sazlamalary — [`lib/data/remote/postgres_config.dart`](lib/data/remote/postgres_config.dart).

### 2. Programma

Bazanyň paroly koda ýazylmaýar, ýygnananda berilýär:

```
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -d windows --release --dart-define=PG_PASSWORD=siziň_parolyňyz
```

Taýýar `.exe`:
`build\windows\x64\runner\Release\massage_timer.exe`

## Telefondan birikmek

Telefonda `127.0.0.1` — telefonyň özi. Kompýuteriň ýerli tor salgysy gerek:

1. `postgres_config.dart` içinde `lanHost` — meselem `'192.168.1.50'`
2. `pg_hba.conf` içinde ýerli toruň salgysyna rugsat
3. Brandmauerde 5432 portuny açmak

## Rezerw nusga

```
pg_dump -U postgres -d massage -f backup.sql
```

## Barlag

```
flutter test test/pg_smoke_test.dart
```

Hakyky baza ýazýar we soňunda özünden soň arassalaýar.

## Bellikler

- Repozitoriý açyk, şonuň üçin parol kodda saklanmaýar — `--dart-define`
  arkaly berilýär. Programma köpçülige paýlanjak we baza umumy serwerde
  boljak bolsa, arasynda API gatlagy bolmaly.
- PostgreSQL-de Isar ýaly awtomatiki täzelenme ýok, häzir 2 sekuntda bir
  sorag edilýär. Soň `LISTEN/NOTIFY`-a geçirmeli.
