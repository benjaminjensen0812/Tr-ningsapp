# Træningsapp

Åbn `Traeningsapp.xcodeproj` i Xcode og samme projektmappe i PhpStorm. Vælg scheme **Traeningsapp**, en iPhone med iOS 17 eller nyere og dit Apple Team under Signing & Capabilities. Kør med ⌘R. Projektet bruger ingen eksterne pakker.

## Første træning

- A, B og C følger [Figma](https://www.figma.com/design/U03cfB3jqYZPlu8xvu9Dnm/Untitled?node-id=95-5). Tilpas eksempelvægtene med blyanten og tryk på en øvelse. Træk i håndtaget for at sortere.
- Under træning kan du trykke på en sætrække og rette tallene direkte. Ændringer gemmes straks i det aktive pas. Pilen øverst gemmer din plads. Oversigt giver adgang til alle sæt og tidlig afslutning.
- Under Historik kan du swipe til venstre på et pas, trykke på Slet og bekræfte. Passet fjernes permanent fra historik, ugeoversigt og progression. Programmet og øvelserne bevares.
- Tillad notifikationer ved første registrering for at få besked ved pauseslut. En gemt slutdato styrer nedtællingen. Varigheden inkluderer tiden i baggrunden.
- Import fra Filer og Fotos kopierer videoen til appens lokale lager. Links kræver netværk. Billederne fra Figma er illustrationer. Tilføj egne videoer under Øvelser → blyant.
- SwiftData gemmer biblioteket og hvert pas i separate poster. Øvelses-id forbinder historik, noter og aktuelle programmer. Fjernelse fra et program berører kun programmets plan. Historikken bruger navn, sæt og resultater fra træningsdagen.
- Alle data er lokale. Sletning af appen fjerner også dens lokale data.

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
Appen er forbundet til samme Supabase-projekt som Spor via Supabase Swift 2.56.0 (fastlåst version). Under Indstillinger → Konto kan man logge ind med sin eksisterende Spor-konto. Sessionen gemmes i appens egen Keychain-service; logout gælder kun træningsappen. Den separate tabel `public.training_profiles` bruger RLS og tillader kun læsning og oprettelse af egen profil. Lokal solo-træning fungerer uden login, og eksisterende træningsdata uploades ikke automatisk. Duo-træning og synkronisering af selve træningsdata er endnu ikke implementeret.
