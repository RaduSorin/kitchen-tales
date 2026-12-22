# C3 · Milestone 8 · Tastatură, mini-player și accesibilitate

Baza de comparație este commitul local `302678f`. Mai jos sunt comportamentele așteptate și pașii de validare pe iOS. Rezultatele native sunt încă de obținut.

## Afișarea mini-playerului

| Situație | Comportament așteptat |
| --- | --- |
| iOS 18 până la 26.0 inclusiv | Spațiu rezervat deasupra barei de file. |
| iOS 26.1 sau ulterior, text obișnuit | Accesoriul de sistem al barei de file. La minimizare se păstrează titlul și comanda de redare. |
| Text de accesibilitate, pe toate versiunile | Spațiu rezervat, titlu de până la două rânduri și comenzi pe rând separat. |
| Tastatură pe ecran sau înălțime compactă | Un rând pentru titlu și redare. Apăsarea lungă pe titlu și acțiunile VoiceOver oferă saltul înapoi cu 15 secunde și închiderea. |
| Fără sesiune audio | Nu se rezervă spațiu pentru player. |

Pentru XXLarge și XXXLarge fără tastatură verifică tot varianta compactă. La schimbarea dimensiunii textului în timpul redării trebuie să se păstreze fila și traseul curent. Verifică să existe un singur mini-player.

## Teste locale pe Mac

Alege un simulator de test în `UDID`, în orientare portret, cu tastatura software activă. În Simulator debifează **I/O → Keyboard → Connect Hardware Keyboard** dacă este cazul. Pe iPad folosește inițial tastatura andocată. Pornește din directorul `ios`, cu Xcode și XcodeGen disponibile.

```bash
set -e
: "${UDID:?Alege un simulator iOS de test}"
xcodegen generate
mkdir -p build
out="$(mktemp -d "$PWD/build/c3-keyboard.XXXXXX")"
echo "$out"
xcodebuild test -project KitchenTales.xcodeproj -scheme KitchenTales \
  -destination "id=$UDID" -only-testing:KitchenTalesTests/DesignTests \
  -resultBundlePath "$out/Design.xcresult" CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_QA_OUT="$out" xcodebuild test -project KitchenTales.xcodeproj \
  -scheme KitchenTalesQA -destination "id=$UDID" -parallel-testing-enabled NO \
  -only-testing:KitchenTalesUITests/KeyboardQATests/testX09_ShoppingWhileListening \
  -only-testing:KitchenTalesUITests/KeyboardQATests/testX10_SearchWhileListening \
  -resultBundlePath "$out/Keyboard.xcresult" CODE_SIGNING_ALLOWED=NO
```

- **DesignTests** verifică alegerea locului și formei mini-playerului pentru toate dimensiunile de text.
- **X09** combină aspectul luminos și întunecat cu text standard, AX3 și AX5. Verifică zona tactilă de 44 pt, accesul la comenzile din coș și player, suprapunerea cadrelor, păstrarea produsului când tastatura se închide și golirea câmpului după adăugare.
- **X10** pornește căutarea în Rețete cu text AX3, în tema întunecată. Verifică deschiderea playerului în timpul căutării și păstrarea cuvântului după minimizare.

În Debug, cu contul demo, `-kt-qa-appearance light` sau `dark` selectează tema. Identificatorul butonului de deschidere reflectă tema și dimensiunea de text citite din mediul SwiftUI. Un rezultat precum `mini.open.dark.other` indică o categorie diferită de cele trei așteptate. Lipsa tastaturii software sau imposibilitatea de a rula auditul este marcată ca eșec de verificare. Citește separat liniile `A11Y` din `qa-log.txt`, deoarece constatările individuale sunt înregistrate pentru analiză.

O rulare completă produce 12 capturi pentru coș, două pentru căutare și șapte audituri. Compară pe iPhone compact, iPhone cu Dynamic Island și iPad. Repetă pe iOS 18 și 26.1 sau ulterior.

## Verificări manuale

1. Cu o poveste reală în redare, încearcă pauză, reluare, salt și închidere în timp ce tastezi. Repetă cu VoiceOver. În demo nu există sunet.
2. Alternează tastatura fizică și cea software. Repetă cu tastatura flotantă pe iPad, în fereastră îngustă și cu telefonul rotit. Confirmă că ultimul produs se poate derula deasupra comenzilor.
3. Cu mișcare redusă, schimbă filele, deschide și ascunde tastatura, apoi închide playerul. Verifică dacă dispar animațiile de glisare din aplicație.
4. Adaugă ingrediente dintr-o rețetă și apoi adaugă o poveste în coadă. Verifică lizibilitatea mesajului în ambele teme și anunțarea lui o singură dată. Întrerupe conexiunea pentru o adăugare în coș și verifică păstrarea textului și reîncercarea.
5. În modul copil, caută o poveste permisă cu mini-playerul activ. Verifică accesul la redare și absența acțiunilor pentru adulți.

Pentru regresie rămân valabile [verificările de stare](ios-c3-milestone-6.md) și [scenariile pentru widgeturi](ios-c3-milestone-7.md).
