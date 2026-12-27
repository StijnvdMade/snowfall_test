# Snowfall

Werk vanuit de bestaande checkout. Gebruik Flutter 3.38.9, JDK 17, Android SDK 36 en de Gradle-wrapper. Houd ID nl.stijn.snowfall en de signingroute stabiel. Commit geen private sleutels, lokale SDK-paden, GPS-traces of gezondheidsgegevens.

- lib bevat Nederlandse Flutter-schermen, uitsluitend met platformkanaal snowfall voor Android-functies.
- android/app/src/main/kotlin/nl/stijn/snowfall bevat RideService, Motion, Detection, Metrics, Store, Health, Export en MainActivity. Houd de detector Android-vrij. Synchroniseer parameterbereiken in Detection.kt, settings.dart en de documentatie.
- Gebruik monotone tijd tijdens opnames, markeer ontbrekende waarden en bewaar de configuratie bij iedere automatische detectie. Verhoog VERSION bij algoritmewijzigingen. Houd oude sensorvensters leesbaar.
- Verhoog de SQLite-versie bij schemawijzigingen en test een niet-destructieve migratie. Geen automatische netwerkoverdracht of achtergrondstart.
- Draai dart format lib test en de commando’s uit docs/BUILD.md. Voeg regressietests toe. Controleer bij servicewijzigingen ook docs/TESTPLAN.md. Maak onderscheid tussen gesimuleerde tests en praktijkvalidatie.
