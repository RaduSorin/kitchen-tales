# C3 · Milestone 10 · Preferințe, telefon și caietul de rețete

Baza de comparație este commitul local `5be07d5`. Acestea sunt rezultatele așteptate pentru verificarea pe iOS.

## Parcursuri

| Ecran | Rezultat așteptat |
| --- | --- |
| Profil → Preferințe | În Rețete și Povești, verifică paleta secțiunii. Adaugă un aparat, apoi introdu din nou același nume cu spații la capete. Apare o singură dată. |
| Alimente de evitat | Prima atingere adaugă regula „Evităm”. A doua deschide detaliile. „Renunță” păstrează starea salvată. „Gata” salvează tipul și persoana. Un nume gol se aplică întregii familii. Eliminarea cere confirmare. |
| Vocea poveștilor | Butonul de ascultare lasă vocea selectată neschimbată. Numele alege vocea pentru poveștile noi. În demo, eroarea mostrei oferă reîncercare. |
| Pe acest telefon | Extinderea listei arată titlurile disponibile. Dialogul indică numărul de copii. „Renunță” păstrează copiile. Dimensiunea pe disc este ascunsă în demo. |
| Caietul de rețete | Intră din Profil și din Preferințe. Verifică numărul de rețete, autorii, stilul și formatul. Schimbarea opțiunilor după generare ascunde partajarea fișierului anterior. O selecție goală nu permite generarea. |

## Rulare locală pe Mac

Din `ios`, setează `UDID` pentru un simulator de test. Testele UI folosesc date demo. P03b se oprește înainte de a partaja PDF-ul, iar P04b anulează ștergerea.

```bash
set -e
: "${UDID:?Alege un simulator iOS de test}"
xcodegen generate
mkdir -p build
out="$(mktemp -d "$PWD/build/c3-preferences.XXXXXX")"
echo "$out"
xcodebuild test -project KitchenTales.xcodeproj -scheme KitchenTales \
  -destination "id=$UDID" -only-testing:KitchenTalesTests/ProfileTests \
  -resultBundlePath "$out/Profile.xcresult" CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_QA_OUT="$out" xcodebuild test -project KitchenTales.xcodeproj \
  -scheme KitchenTalesQA -destination "id=$UDID" -parallel-testing-enabled NO \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP03_PrefsAndCookbook \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP03b_CookbookFromProfile \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP03c_DietDraft \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP03d_VoiceSampleRecovery \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP04_PhoneAndCatalog \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP04b_OfflineCopies \
  -resultBundlePath "$out/Preferences.xcresult" CODE_SIGNING_ALLOWED=NO
```

Verifică rezultatele din ambele pachete `.xcresult`, capturile și liniile `A11Y` din `qa-log.txt`. Un audit executat poate raporta probleme. Confirmă că P04b a rulat cu text mărit și aspect întunecat.

## Verificări manuale

1. Pe iPhone compact și iPad, verifică la AX5 lizibilitatea numelor lungi, a rezumatelor și a opțiunilor. Cu VoiceOver verifică ordinea, starea selectată, numele butoanelor audio și anunțul de finalizare a exportului.
2. Cu mostre disponibile într-un cont de test, schimbă rapid vocea în curs de încărcare, apoi oprește redarea și ieși din ecran. Prima cerere nu trebuie să întrerupă a doua mostră. Întrerupe conexiunea, apoi reîncearcă lista de voci și în ecranul pentru schimbarea vocii unei povești.
3. Cu descărcări de test, verifică dimensiunea pe disc, cazul fără copii și cazul cu o descărcare care se termină după deschiderea dialogului. Dacă se confirmă ștergerea, ultima descărcare trebuie să rămână pe telefon și toate poveștile în bibliotecă.
4. Cu fotografii încărcate prin rețea, verifică progresul, blocarea opțiunilor, oprirea și reluarea printr-o nouă generare. Scrierea finală a PDF-ului este sincronă. Dacă o fotografie lipsește, verifică numărul afișat, prezența rețetei în caiet și reîncercarea.
5. Inspectează local PDF-urile A4 și A5 pentru ambele stiluri, cu și fără poze. Compară cu selecția din aplicație, inclusiv favoritele și ordinea alfabetică. Verifică diacriticele și paginarea rețetelor lungi.
