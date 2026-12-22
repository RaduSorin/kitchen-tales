# C3 · Milestone 11 · Consistență vizuală și accesibilitate

Comparația pornește de la commitul local `f296067` și [planșa C3](ios-c3-concept.png). Auditul a comparat planșa cu implementarea SwiftUI. Rezultatele vizuale pe dispozitiv rămân de confirmat în Milestone 12.

## Ce s-a schimbat

| Ecran | Observație din cod | Rezultat de verificat |
| --- | --- | --- |
| Acasă și Povești | Grupurile de rânduri aveau etichete mici cu majuscule, iar Dosare folosea suprafața bucătăriei. | Titlurile urmează aceeași ierarhie cu Favorite și Ascultate recent. Dosarele și separatoarele folosesc paleta Povești. La XXL, acțiunile coboară sub antet. |
| Colecții | Fotografiile din Categorii aveau lățimea fixă de 130 pt. În Povești rămâneau două coperte pe rând și pe ecrane late. | Lățimea urmărește grila și spațiul disponibil. La dimensiunile de accesibilitate apare un singur card pe lățime. Verifică și derularea până la ultimul titlu. |
| Rețete → Revistă | Fotografia și titlul deschideau separat aceeași rețetă. Eticheta categoriei era suprapusă pe fotografie. | Categoria și titlul se citesc pe hârtie. Fotografia și titlul au o singură oprire VoiceOver. Planificarea și coșul rămân acțiuni distincte. |
| Povești → Raft | Un cotor putea avea 22 pt, cu text teracotă pe fond închis. | Fiecare cotor are cel puțin 44 pt. Prima atingere selectează cartea, a doua pornește ascultarea. Titlul complet apare deasupra raftului la text de accesibilitate. |
| Povești → Cover Flow | Marginea de 80 pt centra prima copertă de 220 pt numai la o lățime de 380 pt. | Prima și ultima copertă se pot centra pe iPhone și iPad. Cu Reduce Motion activ, copertele sunt separate și fără transformări. |

## Verificări înainte de simulator

- La 375 pt, după marginile laterale de câte 20 pt, rămân două carduri de 161,5 pt cu un interval de 12 pt. La XXL, pragul de 164 pt trece același ecran la o coloană.
- Calculul sRGB pentru cele opt cotoare folosește ambele capete ale gradientului, textul ivoire și auriu, cu și fără reflexia albă de 6%. Minimul estimat este 5,04:1. Verifică separat afișarea reală și antialiasingul.
- Modelul de fundal rămâne la 12% în Rețete în modul luminos. La contrast sporit sau transparență redusă, hârtia rămâne fără desen.

## Rulare locală pe Mac

Din `ios`, setează `UDID` pentru un simulator iOS de test. Folosește același simulator, limbă, orientare și aceleași date demo când compari capturile.

```bash
set -e
: "${UDID:?Alege un simulator iOS de test}"
xcodegen generate
mkdir -p build
out="$(mktemp -d "$PWD/build/c3-polish.XXXXXX")"
echo "$out"
xcodebuild test -project KitchenTales.xcodeproj -scheme KitchenTales \
  -destination "id=$UDID" -only-testing:KitchenTalesTests/DesignTests \
  -only-testing:KitchenTalesTests/RecipeRedesignTests \
  -resultBundlePath "$out/Design.xcresult" CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_QA_OUT="$out" xcodebuild test -project KitchenTales.xcodeproj \
  -scheme KitchenTalesQA -destination "id=$UDID" -parallel-testing-enabled NO \
  -only-testing:KitchenTalesUITests/RecipesQATests/testR01_Home \
  -only-testing:KitchenTalesUITests/RecipesQATests/testR06_RecipesList \
  -only-testing:KitchenTalesUITests/RecipesQATests/testR06b_MagazineLargeText \
  -only-testing:KitchenTalesUITests/StoriesQATests/testS01_StoriesHome \
  -only-testing:KitchenTalesUITests/StoriesQATests/testS03b_ShelfSelection \
  -only-testing:KitchenTalesUITests/StoriesQATests/testS03c_CenteredCover \
  -resultBundlePath "$out/Visual.xcresult" CODE_SIGNING_ALLOWED=NO
```

Verifică ambele pachete `.xcresult`, capturile și liniile `A11Y` din `qa-log.txt`. Rularea auditului poate produce constatări chiar și când testul trece.

## Verificări vizuale pentru Milestone 12

1. Repetă pe iPhone compact, iPhone de 390 pt și iPad în fereastră îngustă. Controlează marginile, rândurile cu titluri lungi și schimbarea orientării la text standard, XXL și AX5.
2. Pe ambele teme, verifică o rețetă fără fotografie și o poveste începută. Progresul trebuie să se distingă sub copertă. Verifică titlul, timpul rămas și ordinea acțiunilor cu VoiceOver.
3. Cu Reduce Motion activ, verifică trecerea între cărți și oprirea animațiilor. În Raft, testează glisarea, selecția după filtrare, ultima carte, derularea pe verticală și utilizarea în peisaj. La transparență redusă antetul fix trebuie să fie opac.
4. În Revistă, verifică meniul contextual, planificarea, adăugarea în listă și o rețetă fără ingrediente. Revino în Grilă și verifică filtrele și favoritele. În Categorii, deschide toate rețetele dintr-o categorie și revino.
