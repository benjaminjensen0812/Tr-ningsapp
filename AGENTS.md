# Træningsapp

## Projekt
Native SwiftUI-app til iPhone. Brug samme projektmappe i Xcode og PhpStorm. Xcode bruges til build, simulator, fysisk iPhone og signering. Ingen Expo. Hold appen separat fra Spor.

## Produkt
- Program A, B og C. Rediger rækkefølge, øvelser, sæt, rep range og vægt.
- Øvelsesbank med selvvalgt video, personlig note og historik. Fjernelse fra et program må ikke slette øvelsen eller historikken.
- Aktiv træning viser én øvelse ad gangen med alle sæt, tidligere vægt/reps, tydelig registrering og hurtig justering. Gem også ved ændringer i programmet.
- Start en 3-minutters pause efter hvert registreret sæt. Pausen skal fortsætte ved øvelsesskift. Mulighed for forlængelse og overspring. Registrer samlet træningsvarighed.
- Naviger mellem øvelser, spring enkelte sæt eller øvelser over, afslut med bekræftelse og gem det faktiske resultat.
- Historik for træningspas og progression per øvelse. Uregistrerede sæt må ikke tælles som gennemførte.
- Fokus på enkel betjening, tydelige tal og store trykflader.

## Design
Figma: https://www.figma.com/design/U03cfB3jqYZPlu8xvu9Dnm/Untitled?node-id=95-5
Lyse baggrunde, hvide kort, sort primærknap, lilla accent og grøn gennemførelsesstatus. Brug native SwiftUI hvor det giver mening. Figma indeholder eksempeldata, og brugeren leverer videoer senere.

## Udvikling
Hold funktioner og datamodel adskilt fra views, undgå unødvendige afhængigheder, og test både normale flows og afbrudt træning. Behold SwiftData til solo-træning. Samme Supabase-projekt som Spor er tilsluttet med separat training_profiles-tabel og RLS. Ingen ændringer af Spor-tabeller, Auth-konfiguration eller eksisterende historik. Duo-træning og træningssynkronisering er endnu ikke implementeret.
