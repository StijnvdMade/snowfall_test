# Detector 1.0.0

De detector in Detection.kt is pure Kotlin. De code verwerkt samples op basis van sensortijd. Het verschil tussen de systeemklok en elapsedRealtime bij de start zet monotone tijden om naar Unix-milliseconden. Een onjuiste telefoonklok werkt door in tijdstempels en hartslagkoppeling.

## Signalen

1. De accelerometer levert drie assen inclusief zwaartekracht. De norm gedeeld door 9,80665 geeft g. De laatst beschikbare gyroscoopvector binnen 200 ms (maximaal 50 ms voorloop) levert rotatie in rad/s. Normen maken de drempels onafhankelijk van de gekozen as. De richting van de geschatte zwaartekracht kan veranderen als de telefoon in je zak draait.
2. Een ArrayDeque bewaart een schuivend venster. Een hiaat groter dan maximaal 250 ms of drie sampleperioden, afhankelijk van welke grens hoger is, wist het venster. Bij een overschrijding van de effectieve impactdrempel begint één kandidaat. Bewaar vooraf minimaal het maximum van buffer en snelheidsvenster en achteraf het maximum van buffer en rustduur plus één seconde, voor zover beschikbaar. Een tweede gebeurtenis binnen dit venster kan samenvallen met de eerste. Stoppen of pauzeren breekt een lopende kandidaat af.
3. De hoogste g-waarde in de eerste 600 ms bepaalt het valmoment. Meet maximale rotatie binnen ±900 ms van die piek. De GPS-positie is de dichtstbijzijnde geldige fix binnen ±3 s. De snelheid vooraf is de laatste geldige snelheid binnen het ingestelde venster voor de eerste overschrijding. Vergelijk met de laatste geldige snelheid na de piek. Ontbrekende metingen blijven leeg.
4. Houdingsverandering gebruikt de gemiddelde acceleratie 1100 tot 200 ms vóór de trigger en de laatste 600 ms van het venster. De hoek moet circa 49° overschrijden met voldoende sterke vectoren. Rust betekent een aaneengesloten interval binnen 0,16 g van 1 g, rotatie onder 0,55 rad/s indien beschikbaar en een laatste snelheid onder 6 km/u indien beschikbaar.
5. Een mogelijke sprong met minstens circa 120 ms aan samples onder 0,45 g kort vóór impact zonder kanteling of vertraging valt af. Vereis rust óf zowel vertraging als kanteling. Vereis daarnaast minstens één van rotatie, kanteling en vertraging. Daardoor kan een val bij lage snelheid ook zonder GPS meetellen. Alleen een schok volstaat nooit.
6. Zekerheid is een heuristische score van maximaal 100. Impact telt 25, rotatie 20, kanteling 20, rust 25, vertraging 15 en een piek vanaf 1,4 maal de effectieve drempel 5 extra. Registreer vanaf de minimumscore en onderdruk nieuwe triggers tot het einde van de cooldown. De afzonderlijke impactscore is afgerond 15 × (piek in g − 1), begrensd op 0–100. Dit is telefoonbeweging. Er is geen medische of statistische validatie.

## Instellingen

| Sleutel | Bereik | Standaard | Betekenis |
|---|---|---|---|
| impact | 1,3–6 g | 2,4 | Effectief 1 + (impact − 1) / sensitivity |
| spin | 0,5–10 rad/s | 3 | Effectief spin / sensitivity |
| drop | 1–35 km/u | 7 | Minimaal snelheidsverlies |
| rest | 0,5–5 s | 1,5 | Rust na de piek |
| cooldown | 3–60 s | 10 | Minimale tijd vanaf de vorige valpiek |
| sensitivity | 0,7–1,3 | 1 | Schaal van beide bewegingsdrempels |
| hz | 10–100 Hz | 50 | Aangevraagde frequentie, werkelijke levering verschilt |
| gps | 1–10 s | 1 | Minimuminterval GPS, lange intervallen kunnen de valpositie missen |
| before | 1–15 s | 4 | Ouderdomsgrens eerdere snelheid |
| buffer | 3–15 s | 5 | Sensorvenster per zijde, langer geeft meer geheugenverbruik en vertraging |
| minimum | 50–100 | 70 | Minimale zekerheid |

Gebalanceerd en herstellen gebruiken bovenstaande waarden. Hoog kiest factor 1,2, minimum 60 en rust 1 s. Laag kiest factor 0,8, minimum 85 en rust 2 s. Afwijkende combinaties heten Aangepast.

## Route en analyses

De app accepteert GPS met een gerapporteerde horizontale nauwkeurigheid tot 30 m. Snelheden boven 180 km/u en gerapporteerde snelheidsfouten boven 2 m/s vallen af. Bij verticale fouten boven 20 m blijft hoogte leeg. Hoogte is de door Android geleverde GPS-hoogte en kan afwijken van de pisteborden. Een 8 m drempel onderdrukt kleine hoogtefluctuaties.

Een nieuw segment start na pauze of meer dan het maximum van 6 s en drie GPS-intervallen zonder geldige fix. Een grote sprong boven 55 m/s plus de gezamenlijke positiefout valt af. Alleen segmentintervallen met geldige eindsnelheid vanaf 3 km/u dragen bij aan bewegingstijd en afstand. Lagere geldige snelheden tellen als stilstand. Zonder snelheden kan de getelde afstand nul blijven terwijl er wel routepunten zijn. De gemiddelde snelheid gebruikt de getelde afstand gedeeld door bewegingstijd. Liften kunnen meetellen. De schatting per afdaling telt vallen tussen lokale top en dal bij minstens 40 m daling en sluit het traject na 25 m stijging of een segmentgrens. Dit is geen betrouwbare liftherkenning.

## Export en herhaling

Tijden in CSV, JSON en SQLite zijn Unix-ms. GPX gebruikt UTC. Coördinaten staan in graden, nauwkeurigheid en hoogte in meter, snelheid in km/u, piek in g en rotatie in rad/s. De ruwe CSV bevat per accelerometerframe de drie assen in m/s², gekoppelde gyro-assen in rad/s en de laatst bekende GPS-fix met eigen tijd. Dezelfde fix kan terugkomen. Lege velden zijn onbekend. GPX slaat afgewezen vallen over. CSV en JSON bewaren alle nog aanwezige beoordelingen.

Automatische vallen bevatten algoritmeversie en configuratie. Handmatig toegevoegde vallen hebben geen algoritme of ruwe sensorreeks. Replay draait de huidige detector op één opgeslagen venster zonder de eerdere beoordeling te wijzigen. Langere vensters en hogere bemonstering kunnen geen ontbrekende data terughalen. Vergelijk daarom ook kortere buffers. De app slaat geen volledige dag aan bewegingssensoren op. Gemiste vallen zonder opgenomen venster zijn niet achteraf te simuleren.
