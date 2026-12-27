# Bouwen en bijwerken

Gebruik Flutter 3.38.9 (Dart 3.10.8), JDK 17, Android SDK 36, Build Tools 35 en 36, NDK 28.2.13676358 en CMake 3.22.1. Gradle 8.14.3 wordt via de wrapper geïnstalleerd. Controleer met `flutter doctor -v` en beoordeel zo nodig de Android-licenties met `flutter doctor --android-licenses`.

Voer vanuit de projectmap uit op Linux of macOS met Android SDK en Flutter op PATH.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --no-pub --target-platform android-arm64 --build-number 1
(cd android && ./gradlew :app:testReleaseUnitTest -Ptarget-platform=android-arm64)
```

De uitvoer staat in `build/app/outputs/flutter-apk/app-release.apk`. De eerste build downloadt SDK- en Maven-onderdelen. Na installatie werkt de app zonder netwerk. Gebruik voor een aangesloten testtelefoon ook `flutter run --release`. Verhoog het buildnummer bij lokale updates.

## Eenmalig vaste ondertekening

Maak de sleutel op een vertrouwde computer buiten de repository. Bewaar twee beveiligde offline kopieën van keystore, alias en wachtwoorden. Voer wachtwoorden interactief in. Het volgende voorbeeld gebruikt JKS.

```sh
umask 077
keytool -genkeypair -storetype JKS -keystore "$HOME/snowfall.jks" \
  -alias snowfall -keyalg RSA -keysize 3072 -validity 12000
```

Ga in GitHub naar Settings → Secrets and variables → Actions → New repository secret. Vul alle vier de waarden in. Plaats ze nooit in een issue, commit of chat.

| Secret | Inhoud |
|---|---|
| KEYSTORE_B64 | Base64 van de volledige JKS, zonder regelafbrekingen |
| STORE_PASSWORD | Wachtwoord van de keystore |
| KEY_ALIAS | snowfall of de gekozen alias |
| KEY_PASSWORD | Wachtwoord van de sleutel, eventueel gelijk aan STORE_PASSWORD |

Kopieer de uitvoer van `openssl base64 -A -in "$HOME/snowfall.jks"` rechtstreeks naar het secret en wis het klembord. Voor lokale vaste ondertekening wijst de omgevingsvariabele SNOW_KEYSTORE naar het absolute JKS-pad en zijn de drie overige waarden beschikbaar via een beveiligde omgeving. Controleer het certificaat met `apksigner verify --print-certs bestand.apk`.

Zonder secrets gebruikt de releaseconfiguratie de lokale Android-testsleutel. GitHub-hosted runners hebben geen vaste testsleutel. Met gedeeltelijke configuratie stopt de workflow. Een andere sleutel vereist doorgaans de-installatie en wist de lokale ritten. Een SQLite-export laat je de gegevens extern raadplegen. Plan de overstap vóór de eerste echte opnames. Houd package-ID `nl.stijn.snowfall` en je vaste sleutel gelijk.

## GitHub

Een push naar main of **Actions → Snowfall Android → Run workflow** start analyse, tests en APK-build. De workflow gebruikt het oplopende runnummer als versionCode. Een herhaling van dezelfde run behoudt dit nummer. De semantische versie komt uit pubspec.yaml. Behoud de workflow-identiteit bij updates. De artifact bevat APK en SHA-256. Op main maakt een afzonderlijke job met contents:write een pre-release met downloadbare APK. Controleer de melding over de sleutel. Logs staan per stap bij de run. Als releasebeleid tagcreatie blokkeert blijft het buildartifact bruikbaar.

Gebruik alleen vertrouwde code met signing-secrets en bescherm main. GitHub Actions gebruikt de inbegrepen runnercapaciteit. Voor een privérepository gelden minuten- en opslaglimieten. Houd betaalde overschrijdingen uitgeschakeld.
