# C3 · Milestone 7 · Widgeturi și cronometre

Punctul de plecare este commitul local `1440b6b`. Scenariile de mai jos descriu rezultatele așteptate. Capturile native, VoiceOver și rularea pe dispozitiv sunt încă de verificat.

## Ce se poate verifica fără un cont

În Xcode, în targetul `KitchenTalesWidgets` cu configurația Debug, deschide `Widgets/WidgetPreviews.swift`. Parcurge intrările fiecărei previzualizări. Datele sunt locale. Pentru cronometru, previzualizarea arată conținutul cardului la 320 pt. Dynamic Island și comenzile interactive necesită verificări separate.

| Suprafață | Verificare vizuală |
| --- | --- |
| Ce gătim azi, mic | Titlu pe hârtie, simbol în lipsa imaginii, diferență vizibilă între preparatul planificat și o idee. |
| Ce gătim azi, mediu | În ziua liberă se văd ambele acțiuni. Un titlu lung nu trebuie să împingă butoanele din cadru. |
| Povestea de diseară | Pentru povestea începută, verifică procentul ascultat și acțiunea „Continuă”. Un exemplu fără identificator nu are buton de redare. |
| Fără cont | Se cere autentificarea. Lista de cumpărături afișează simbolul coșului, fără un număr fictiv. |
| Cronometre | Pauza păstrează timpul rămas. La expirare apare „Gata”. Două cronometre afișează două rânduri distincte. |

Compară modul luminos și întunecat, textul obișnuit și textul mare, apoi aspectul colorat de sistem. Pe hârtia deschisă, modelul are opacitate 12% la rețete și 8,5% la povești. Pe hârtia închisă are 11%. Cu contrast sporit sau transparență redusă, hârtia rămâne simplă. În modul monocrom verifică lizibilitatea butoanelor conturate.

## Rulare locală pe Mac

Din directorul `ios`, cu un simulator de test ales în variabila `UDID`, se pot rula separat testele unitare și scenariile de navigare. Folosește un simulator de test fără date personale. Comenzile nu publică rezultatele.

```bash
set -e
: "${UDID:?Alege un simulator iOS de test}"
xcodegen generate
mkdir -p build
out="$(mktemp -d "$PWD/build/c3-qa.XXXXXX")"
echo "$out"
xcodebuild test -project KitchenTales.xcodeproj -scheme KitchenTales \
  -destination "id=$UDID" -resultBundlePath "$out/Unit.xcresult" \
  CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_QA_OUT="$out" xcodebuild test -project KitchenTales.xcodeproj \
  -scheme KitchenTalesQA -destination "id=$UDID" -parallel-testing-enabled NO \
  -only-testing:KitchenTalesUITests/SystemQATests/testX01_DeepLinks \
  -only-testing:KitchenTalesUITests/SystemQATests/testX01b_EmptyStoryWidget \
  -only-testing:KitchenTalesUITests/SystemQATests/testX02_DeepLinksInKidMode \
  -only-testing:KitchenTalesUITests/StoriesQATests/testS01_StoriesHome \
  -resultBundlePath "$out/Navigation.xcresult" CODE_SIGNING_ALLOWED=NO
```

`WidgetTests` verifică destinațiile și fazele cronometrelor. X01b deschide din exterior linkul cardului gol după ce utilizatorul a părăsit Biblioteca pentru Acasă. Trebuie să apară pagina principală Povești, fără pornirea redării. S01 acoperă separat revenirea obișnuită între file și păstrarea poziției. Verifică și liniile `A11Y` din `qa-log.txt`. Un audit care nu a putut rula necesită reluare.

## Pe dispozitiv, cu versiune semnată și App Group funcțional

1. Adaugă widgeturile pe ecranul principal și pe ecranul blocat. Folosește fotografii deschise și întunecate, apoi o rețetă și o poveste fără imagine. Verifică la text mare și cu VoiceOver. Ascultă titlul, procentul redat și numele acțiunii. Imaginile decorative nu ar trebui anunțate.
2. Lasă ziua liberă, cu idei disponibile. Widgetul de pe ecranul blocat arată lipsa planului și deschide Săptămâna. Widgetul principal deschide ideea afișată. În varianta medie, schimbă ideea, apoi adaug-o în plan. Verifică rețeta după actualizare și din nou după miezul nopții.
3. Cu biblioteca goală verifică deschiderea paginii Povești. Cu o poveste începută verifică reluarea din ambele dimensiuni. Schimbă titlul, coperta și zilele rutinei, apoi verifică actualizarea. În modul copil verifică separat restricțiile pentru dosare și linkurile spre bucătărie.
4. Pornește un cronometru, pune-l în pauză, adaugă un minut, reia-l și lasă-l să expire. Compară ecranul blocat și Dynamic Island în variantele compactă, minimă și extinsă. Verifică saltul la pasul următor și ultimul pas. Repetă cu două cronometre și confirmă că al doilea continuă după expirarea primului.
5. După deconectare verifică dispariția titlurilor, imaginilor și numărului de cumpărături. Pe simulatorul nesemnat aplicația și extensia au stocare separată. Lansările demo nu scriu în App Group.

Pentru regresia aplicației se păstrează [inventarul C3](ios-c3-milestone-1.md) și [verificările de stare și accesibilitate](ios-c3-milestone-6.md).
