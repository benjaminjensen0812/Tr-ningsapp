# Træningsapp

Åbn `Traeningsapp.xcodeproj` i Xcode og samme projektmappe i PhpStorm. Vælg scheme **Traeningsapp**, en iPhone med iOS 17 eller nyere og dit Apple Team under Signing & Capabilities. Kør med ⌘R. Xcode henter den fastlåste Supabase Swift-pakke ved første build.

## Første træning

- A, B og C følger [Figma](https://www.figma.com/design/U03cfB3jqYZPlu8xvu9Dnm/Untitled?node-id=95-5). Tilpas eksempelvægtene med blyanten og tryk på en øvelse. Træk i håndtaget for at sortere.
- Under træning kan du trykke på en sætrække og rette tallene direkte. Ændringer gemmes straks i det aktive pas. Pilen øverst gemmer din plads. Oversigt giver adgang til alle sæt og tidlig afslutning.
- Under Historik kan du swipe til venstre på et pas, trykke på Slet og bekræfte. Passet fjernes permanent fra historik, ugeoversigt og progression. Programmet og øvelserne bevares.
- Tillad notifikationer ved første registrering for at få besked ved pauseslut. En gemt slutdato styrer nedtællingen. Varigheden inkluderer tiden i baggrunden.
- Import fra Filer og Fotos kopierer videoen til appens lokale lager. Links kræver netværk. Billederne fra Figma er illustrationer. Tilføj egne videoer under Øvelser → blyant.
- SwiftData gemmer biblioteket og hvert pas i separate poster. Øvelses-id forbinder historik, noter og aktuelle programmer. Fjernelse fra et program berører kun programmets plan. Historikken bruger navn, sæt og resultater fra træningsdagen.
- Solohistorik, personlige noter og videofiler ligger lokalt. Sletning af appen fjerner dens lokale data. Se nedenfor, hvilke Duo-data der gemmes på serveren.

## Test

Kør ⌘U med en iPhone-simulator. UI-testene bruger deres egen midlertidige database. Test af træningslogik og lagring kan køres på Mac med Xcode fra projektmappen.

```sh
mkdir -p build
xcrun swiftc Traeningsapp/Training.swift Traeningsapp/Store.swift Tests/Flows.swift -o build/flows
build/flows
```

På fysisk iPhone bør du kontrollere notifikation med låst skærm, lyd og haptik, videoimport og afspilning i flytilstand samt tastatur med decimalkomma. Afslut et delvist pas, rediger programmet og sammenlign historikken før og efter.

## Statistik og opsummering

Statistik læser den eksisterende historik uden ændringer af SwiftData. Et pas tæller fra første registrerede sæt, når det er afsluttet. En øvelse tæller én gang pr. pas med mindst ét registreret sæt. Volumen er summen af kg gange gentagelser. Sæt med 0 kg giver stadig gentagelser og sæt. Muskelgruppen følger øvelsens aktuelle placering i banken.

Filteret bruger passets startdato og inkluderer i dag. Uger starter mandag. Graferne viser kun den del af den første og sidste uge eller måned, der ligger i perioden. Tryk på grafen for at se dato og værdi. Procenten sammenligner første og seneste måling i perioden, når den første er større end nul. Estimeret 1RM bruger Epleys formel, vægt × (1 + gentagelser / 30). For én gentagelse bruges den faktiske vægt.

Hver øvelse har separate rekorder for vægt, volumen pr. pas og gentagelser ved hver vægt. Første måling er udgangspunktet. Senere forbedringer tælles højst én gang pr. kategori og pas. Sammenligningen bruger også tidligere pas uden for den valgte periode. Sletning genberegner tallene. En capybara svarer illustrativt til 50 kg.

Kør beregningstesten med følgende kommandoer fra projektmappen.

```sh
mkdir -p build
xcrun swiftc Traeningsapp/Training.swift Traeningsapp/Statistics.swift Tests/StatisticsTests.swift -o build/statistics
build/statistics
```

## Supabase-konto
Appen er forbundet til samme Supabase-projekt som Spor via Supabase Swift 2.56.0 (fastlåst version). Under Indstillinger → Konto kan man logge ind med sin eksisterende Spor-konto. Sessionen gemmes i appens egen Keychain-service; logout gælder kun træningsappen. Den separate tabel `public.training_profiles` bruger RLS og tillader kun læsning og oprettelse af egen profil. Lokal solo-træning fungerer uden login, og eksisterende træningsdata uploades ikke automatisk. Duo bruger samme login og har egne tabeller.

## Duo på to iPhones

1. Installér samme version på begge iPhones. Åbn **Duo** på forsiden, log ind med hver jeres Spor-konto og vælg hvert jeres visningsnavn.
2. Kopiér den ene vennekode til den anden telefon. Vælg **Send anmodning** og derefter **Acceptér** på den første telefon.
3. Åbn et program på værtens telefon. Vælg **Træn sammen** og invitér makkeren. Makkeren åbner **Duo** og vælger **Acceptér invitation**. Alternativt kan værten oprette en sessionskode, som den anden indtaster under **Brug kode**. En åben kode gælder i 24 timer og kan bruges af den første anden bruger med koden.
4. Værten starter. Registrér eksempelvis 60 kg × 8 og 60,5 kg × 8 på hver sin telefon. Kontrollér turskifte og individuel pause. Tryk på et eget grønt sæt for at rette det. En privat note følger øvelsen på den pågældende telefon.
5. Slå kortvarigt flytilstand til under et sæt. Genåbn appen og brug **Genoptag**. Kontrollér, at den registrerede række kun optræder én gang efter synkronisering. Spring resten af øvelsen over på begge telefoner og kontrollér skiftet.
6. Vælg **Duo → Afslut for begge** og bekræft. De to eksempelsæt alene giver tilsammen 964 kg, cirka 19 capybaraer. Kontrollér egne sæt under **Historik**. Prøv i et nyt pas **Duo → Fortsæt alene** og kontrollér, at begge kan afslutte individuelt.

Når begge har registreret eller sprunget alle sæt over, afsluttes passet automatisk. Ved afbrudt forbindelse gemmes en afventende registrering, mens serveren afgør næste tur. Fortsætter man alene, beholdes de bekræftede sæt. Ved genforbindelse får den anden deltager besked om, at sessionen er forladt. iOS kan suspendere appen i baggrunden. Turskifte giver haptik og en lokal besked, når appen modtager opdateringen. Der er ingen ekstern push-tjeneste til en lukket app. Alarmen ved pauseslut planlægges separat.

### Data og adgang

Duo gemmer visningsnavn, koder, relationer, session, øvelsesnavne, muskelgrupper, sætplan og individuelle registreringer på Supabase. Egen vægt, historik, noter og videoer sendes ikke som del af programmet. Øvelser matches lokalt efter navn. Mangler en øvelse, oprettes den i banken. Tidligere egne sæt bruges til forudfyldning. Makkeren får status og samlede tal. Lokal sletning fra Historik sletter ikke serverens Duo-session.

Migrationen ligger i `supabase/migrations/20261229213413_training_duo.sql` og er installeret i det tilsluttede projekt. Serveren kontrollerer Auth-id, deltagelse, tur og versionsnummer under rækkelås. Det private skema har RLS og ingen direkte klientadgang til tabeller. Den offentlige Realtime-tabel indeholder kun en ændringstæller pr. bruger. Appen henter en autoriseret status efter hvert signal og med jævne mellemrum ved afbrydelser.

### Parret simulatorprøve

Kør fra projektmappen. Testmotoren bruger lokal PostgreSQL med syntetiske identiteter og den samme SQL-migration. Den afbryder det første svar efter lagring. Prøven tester HTTP-genoprettelse og erstatter ikke en afprøvning af Supabase Auth og Realtime med to rigtige konti.

```sh
npm install --prefix build/duo-test --ignore-scripts --no-audit --no-fund @electric-sql/pglite@0.3.14
xcodebuild -project Traeningsapp.xcodeproj -scheme Traeningsapp -destination 'platform=iOS Simulator,name=iPhone 17e' -derivedDataPath build/Duo build-for-testing
node Tests/DuoServer.mjs
```

Kør `bash Tests/run-pair.sh` i en anden terminal. Standarderne er iPhone 17e og iPhone 18 Pro. Angiv eventuelt HOST_PHONE og GUEST_PHONE. Stop den lokale testserver med Ctrl+C efter prøven, og start den på ny før næste kørsel. Almindelig ⌘U springer parprøverne over.
