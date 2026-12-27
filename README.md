# Snowfall

Offline snowboardlogboek voor Android 14 t/m 16 (API 34–36). De ARM64-build is bedoeld voor onder meer de OnePlus 11. Flutter tekent de interface. Een Kotlin-service registreert GPS en beweging onafhankelijk van het Flutter-scherm. Geen account, abonnement of API-sleutel nodig. De internettoestemming dient voor de optionele kaart in het logboek. Opnemen en valdetectie werken offline.

**Experimenteel sportlogboek.** Een harde telefoonbeweging kan ten onrechte als val tellen. Een zachte val kan ontbreken. De score zegt niets over letsel. Snowfall stuurt geen alarm.

## Op je telefoon

1. Log op GitHub in met toegang tot de repository. Open [Releases](https://github.com/StijnvdMade/snowfall_test/releases). Kies de recentste pre-release en tik onder Assets op het bestand met `arm64.apk`.
2. Ontbreekt de release, kijk dan in [Actions](https://github.com/StijnvdMade/snowfall_test/actions/workflows/android.yml). Kies een geslaagde build en download het artifact **Snowfall-arm64**. Pak de zip uit. Het bestand SHA256SUMS bevat de controlewaarde van de APK.
3. Open de APK vanuit Bestanden en geef alleen die bron zo nodig tijdelijk installatietoegang. Controleer de ondertekening vóór je opnames wilt bewaren. Een testsleutel wisselt per GitHub-run. Gebruik voor blijvende gegevens vanaf de eerste echte rit de [vaste sleutel](docs/BUILD.md).
4. Zet locatie aan en kies **Start rit**. Sta precieze locatie tijdens gebruik en meldingen toe. Op de OnePlus kan de instelling onder Apps → App-beheer → Snowfall → Batterijgebruik staan. Sta achtergrondactiviteit toe en kies zo nodig niet optimaliseren. Namen verschillen per OxygenOS-versie.
5. Wacht buiten op groene indicatoren. Oranje betekent geen recente geldige meting. Pauzeer, hervat en stop via de app of melding. Wacht na een mogelijke val minstens het ingestelde meetvenster voor je pauzeert of stopt. Controleer aan het eind of de melding weg is.

## Terugkijken

- Het logboek groepeert ritten naar lokale startdag. Tik op een rit voor de route, hoogte, duur, valvrije periode en onderbrekingen. Kies **Toon kaart** om je GPS-route boven op [OpenStreetMap](https://www.openstreetmap.org/copyright) te zien. Je keuze geldt ook voor andere ritten en valdetails. Met **Raster** zet je de online achtergrond weer uit. Gebruik het pictogram voor volledig scherm om te schuiven en het vizier om de hele route terug te vinden. Zoomen kan ook met twee vingers.
- De vallenlijst en het detail tonen de kloktijd en het aantal actieve minuten en seconden sinds de start. Handmatige pauzes tellen niet mee. Stilstaan en GPS-uitval tellen wel mee zolang de rit loopt. Op het detailkaartje markeert oranje de geschatte positie met de gerapporteerde horizontale GPS-nauwkeurigheid. Het lokale spoor omvat maximaal 30 seconden aan beide kanten. Zonder bruikbare positie verschijnt geen valkaart.
- Bij ingeschakelde kaarten vraagt flutter_map alleen de zichtbare kaarttegels op bij tile.openstreetmap.org. De dienst ontvangt je IP-adres en kan het bekeken gebied afleiden. Je spoor, exacte valgegevens en hartslag worden niet meegestuurd. De bronvermelding opent bij aantikken de licentiepagina in je browser. Voor deze persoonlijke app gelden de [gebruiksvoorwaarden voor kaarttegels](https://operations.osmfoundation.org/policies/tiles/). Er is geen bulkdownload of aparte pistelaag. De HTTP-cache kan eerder bekeken delen offline tonen zolang die beschikbaar en geldig zijn. Android mag deze cache opruimen. Bij ontbrekende kaartdelen blijft het noordgerichte raster met je GPS-spoor zichtbaar. Tik na verbindingsherstel op **Kaart opnieuw laden**.
- Tik op een oranje marker of valregel. Bevestig, markeer als onjuist, verwijder of test de opgeslagen sensoren met je huidige instellingen. Onjuiste meldingen blijven beschikbaar voor analyse en tellen niet mee. Voeg gemiste vallen toe via de lokale tijd in UU:MM:SS. Bij een meerdaagse rit wissel je de datum door erop te tikken.
- Gebruik Sensorlab voor grafieken en een tijdelijke kalibratiemeting. Houd de telefoon in dezelfde zak. Wijzig per proef één parameter. De instellingen gelden voor de volgende rit en voor replay.
- Optioneel synchroniseert Samsung Health de Watch 6 Classic met Health Connect. Geef Samsung Health schrijfrechten voor hartslag. Selecteer in Snowfall bij een beëindigde rit **Hartslag synchroniseren** en sta lezen toe. Herhaal na vertraagde synchronisatie. Alleen metingen van Samsung Health binnen de rit worden geïmporteerd, inclusief pauzes. Een lege import bewaart de eerdere gegevens. Een niet-lege vervangt ze. De grafiek toont beschikbare monsters en verbindt die visueel. Gemiddelden wegen elk monster gelijk. De systeemlimiet voor historische toegang kan oudere gegevens afschermen.
- Gebruik het deelicoon om GPX, CSV, JSON en de sensor-CSV lokaal op te slaan. Instellingen → SQLite-back-up schrijft de volledige database inclusief hartslag en instellingen. Er is geen ingebouwde terugzetfunctie. Bewaar exports privé en versleutel ze zelf als ze buiten het toestel komen. Appgegevens wissen of de app verwijderen wist de lokale database.

## Grenzen van achtergrondwerking

De gebruiker start de locatieservice vanuit de geopende app. De service vraagt geen permanente achtergrondlocatie aan. De sensoren draaien op een eigen Android-thread. Een gedeeltelijke CPU-wake-lock wordt alleen gebruikt bij geregistreerde niet-wekkende sensoren die in slaapstand meetpunten kunnen missen. Hij verloopt na tien minuten, wordt bij actieve opname na acht minuten verlengd en bij pauze of stoppen losgelaten. De melding wordt ongeveer iedere vier seconden bijgewerkt. Android kan blijvende meldingen verbergen of laten wegvegen. Zet meldingen aan.

GPS-punten en voltooide detecties worden direct opgeslagen, ritstatistieken ongeveer elke vier seconden. Android kan het proces beëindigen. De app hervat nooit stilzwijgend na force-stop of herstart. Bij opnieuw openen wordt de vorige rit tot het laatste opslagmoment als onderbroken gemarkeerd. Laatste seconden en onvoltooide detecties kunnen ontbreken. Er is geen garantie voor een volledige skidag op één accu.

## Ontwikkeling

- [Builds, signing en GitHub Actions](docs/BUILD.md)
- [Detectie, parameters, eenheden en replay](docs/DETECTIE.md)
- [Praktijktest en Wear OS-verkenning](docs/TESTPLAN.md)
- [Wijzigingen](CHANGELOG.md) en [projectafspraken](AGENTS.md)
