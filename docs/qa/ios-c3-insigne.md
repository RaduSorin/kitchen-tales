# C3 · Insigne

Baza este `e534e0b`. Galeria folosește aceleași ID-uri, reguli, contoare și date ca aplicația web. Resursele native sunt în `ios/KitchenTales/Resources/BadgePins`. Fiecare intrare din `c3-pins.json` indică numărul planșei, coordonatele x și y și dimensiunile în pixeli. Planșele 1–2 conțin desenele culinare, 3–4 conțin desenele de poveste, iar 5 cuprinde cele două coperte. Cărțile răsfoibile folosesc în continuare timbrele și abțibildurile originale.

## Verificare în Xcode

Din `ios`, setează `UDID` pentru un simulator iOS de test. Testele UI folosesc date demo.

```bash
set -e
: "${UDID:?Alege un simulator iOS de test}"
xcodegen generate
mkdir -p build
out="$(mktemp -d "$PWD/build/c3-pins.XXXXXX")"
echo "$out"
xcodebuild test -project KitchenTales.xcodeproj -scheme KitchenTales \
  -destination "id=$UDID" -only-testing:KitchenTalesTests/BadgeTests \
  -resultBundlePath "$out/Badges.xcresult" CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_QA_OUT="$out" xcodebuild test -project KitchenTales.xcodeproj \
  -scheme KitchenTalesQA -destination "id=$UDID" -parallel-testing-enabled NO \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP06_Badges \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP06b_BadgeSearch \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP06c_NewBadge \
  -resultBundlePath "$out/Gallery.xcresult" CODE_SIGNING_ALLOWED=NO
```

## Parcursuri de confirmat pe dispozitiv

- Din Profil și din Povești verifică totalul, ordinea celor mai recente insigne, progresul și revenirea din ambele colecții. Testează și un profil fără realizări.
- Deschide o colecție, filtrează, caută „bufnita” fără diacritice și deschide detaliile. Verifică și o căutare fără rezultat. O surpriză încă blocată nu trebuie să apară în căutare sau în „Aproape gata”.
- Verifică în ambele teme contururile, desenul de fundal, etichetele la AX5 și ordinea VoiceOver. În modul întunecat ilustrațiile au suport ivoire. Verifică opțiunea de reducere a mișcării.
- La deblocare, „Gata” închide momentul. „Vezi în album” sau „Vezi în pașaport” duce la insignă. Redarea din detalii nu trebuie să consume altă insignă în așteptare. Verifică separat aplicarea limitei de o insignă de ascultare pe seară.
- În modul copil, verifică accesul exclusiv la album și blocarea la expirarea timpului inclusiv cu detaliile deschise. Revino în modul adult pentru insignele culinare rămase.
- Din butonul cu carte deschide și închide ambele cărți clasice. Verifică răsfoirea, revenirea în galerie și persistența datelor după relansare.
