# Implementeringsplan
1. SwiftData, uafhængige pas, sætstatus, genoptagelse og test.
2. Aktiv træning, pause, oversigt og afslutning.
3. Uge, programmer, øvelser, video og progression.
4. Xcode-build, simulator, visuel sammenligning og fysisk testvejledning.

Figma Træningsapp gennemgået 29/12. Brug 95:5, 95:99, 96-serien og 102-serien samt 106 for programredigering. Syv tidligere udkast udeladt. Originalprojekt og milepæle i build/checkpoints.
Fase 1 bestået. Kør Tests/Flows.swift med Training.swift og Store.swift via swiftc.
Fase 2 skrevet. SessionView og notifikationer afventer samlet build med øvrige views.
Fase 3 implementeret og første simulatorbuild gennemført. Visuel kontrol i gang.
Fase 4 i gang. Programfotos og forside korrigeret efter simulatorsammenligning. Release til generic iOS med CODE_SIGNING_ALLOWED=NO gennemført. UI-testmål bruger egen SwiftData-fil på simulatoren.

## 29. december 2026
Fase 1–4 er implementeret i det eksisterende projekt. Se README.md for kørsel. Hvert træningspas og biblioteket har hver sin SwiftData-post. Den aktive træning bruger sluttidspunkt for pause og starttidspunkt for varighed. SwiftUI viser én øvelse ad gangen. Appen bruger native faner, systemikoner og dialoger, samt tre lokale Figma-fotos.

- SwiftData-test på Mac bestået, inklusive genåbning, ændrede programmer og bevaret historik.
- Xcode 27.3 med iPhone 17e på iOS 27.3. Test af komplet pas og afbrudt pas bestået. Programtesten bestået efter præcisering af hvilken knap testen skulle trykke på.
- Usigneret Release-build til iPhone bestået. Deployment target 17.0.
- Faktisk iOS 17, signeret installation, låst skærm, fysisk haptik, egne videoer og netværkslinks skal stadig kontrolleres på enhed. Apple Team er ikke ændret.
Sidste samlede Xcode-test bestået, tre UI-test med nul fejl. Skærmbilleder i build/Skærmbilleder. Slutkopi i build/checkpoints/iphone-v1.tgz.

## Statistik og opsummering
- Statistics.swift beregner tallene fra afsluttede pas. Ingen ændring af de gemte typer, SwiftData eller signering. Første registrering pr. øvelse og rekordtype bruges som udgangspunkt.
- StatisticsView.swift viser de tre områder med fælles filter og trykbare Swift Charts. WorkoutSummary.swift deles af Historik og afslutningsskærmen. Animationen vises kun umiddelbart efter afslutning.
- Beregningstest, SwiftData-test, målrettet UI-test og usigneret iPhone Release-build bestået. Grafer og opsummering visuelt gennemgået i simulatoren. Se build/Skærmbilleder og README.md.
- Samlet Xcode-kørsel bestået med fem UI-tests og nul fejl. Projektkopi i build/checkpoints/statistik.tgz.

## 29. december – Supabase-fundament
- Tilføjet separat træningsprofil og login med eksisterende Spor-konto. Ingen ændringer i Spor-tabeller eller adgangsregler.
- Supabase Swift 2.56.0 og lockfile. RLS kontrolleret med transaktion, der blev rullet tilbage: kun egen profil synlig; anonym læsning ikke tilladt.
- Xcode-build på fysisk iPhone-destination godkendt. Faktisk login skal afprøves af bruger. Duo-træning er næste fase.

## Duo fase 1
Serverregler og tests i supabase/migrations og Tests/Duo.sql. Kontrolleret i en tilbagerullet transaktion med syntetiske identiteter uden Auth-fremmednøglen. Ingen ændring af Spor. Næste fase er Swift-klient og to simulatorer.
Duo-migration installeret via Supabase. RPC og ændringstæller med RLS. Kun træningsappens egne tabeller er tilføjet. Klientens synkronisering, egne historikposter og lokal pause gemt. Brugerflade og tests undervejs.
Duo fase 2. UI, genoptagelse, turskifte, pause, egne noter, rettelser og resultater er implementeret. Første tests i to simulatorer bekræftede invitation og genforbindelse gennem lokal PostgreSQL med tabt svar. Tests/Duo.sql dækker også afvisning af tredjepart, kodeadgang, ejerkontrol ved redigering og forladt session. Testtilpasning til den eksisterende Genoptag-knap er bygget. RLS og Realtime-publicering kontrolleret i det tilsluttede projekt.

## 30. december – Duo
- Migration anvendt. RLS kontrolleret på alle fem Duo-tabeller i Supabase. Kun egen ændringstæller publiceres via Realtime. Ingen ændringer i Spor-tabeller, eksisterende adgangspolitikker eller Auth-indstillinger.
- Parprøve med iPhone 17e og iPhone 18 Pro på iOS 27.3 bestået mod lokal PostgreSQL med samme migration. Testen taber svaret efter første registrering, genstarter gæstens app, springer sæt over, skifter øvelse og sammenligner 480 kg og 484 kg med samlet 964 kg.
- SwiftData-test af to konti og private noter, beregningstest, fem solo-UI-tests samt usigneret Release-build til iPhone bestået. Ingen ændring af Apple Team.
- Næste eksterne kontrol er Supabase Auth og live Realtime på to iPhones med forskellige konti, haptik, netværksskift og låst skærm. Se README.md under Duo på to iPhones. Turskifte kræver at appen modtager opdateringen. Der er ikke konfigureret Apple Push Notification service.
- Sidste parprøve gav to beståede forløb på begge simulatorer, også ved forladt træning og fortsættelse alene. Begge Xcode-resultater viste TEST EXECUTE SUCCEEDED. Den lokale PostgreSQL-testserver er stoppet. Skærmbilleder i build/Skærmbilleder og projektkopi i build/checkpoints/duo.tgz.
