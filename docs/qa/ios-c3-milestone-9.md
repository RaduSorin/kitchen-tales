# C3 · Milestone 9 · Familie, invitații și partajare

Baza de comparație este commitul local `28e6e3d`. Verificările de mai jos descriu rezultatele așteptate în aplicație.

## Parcursuri

| Ecran | Rezultat așteptat |
| --- | --- |
| Profil → Familie și invitații | Administratorul vede Persoane și Invitații. Pentru ceilalți rămân numele spațiului și Ce partajez. Din Povești, verifică paleta secțiunii inclusiv în formularul de invitație. |
| Persoane | Adresa completă, starea și accesul sunt lizibile la text mărit. Retrimiterea aparține doar invitației în așteptare. Butonul este inactiv cât timp se trimite cererea. Rezultatul apare lângă persoană. |
| Lista de persoane indisponibilă | Cu date locale se păstrează rândurile. Fără date locale se afișează eroarea. „Reîncearcă” recitește lista. Un răspuns valid cu zero persoane golește lista. |
| Invitație | Implicit este selectat un spațiu separat. Cealaltă opțiune explică drepturile de modificare. Adresele incomplete țin „Trimite” inactiv. În timpul trimiterii rămân fixe adresa și opțiunea alese. |
| Ce partajez | Căutarea după titlu și filtrul „Partajate” se aplică împreună. Sunt eligibile numai rețetele și poveștile proprii. Numerele din antete se referă la întreaga colecție proprie. |
| Salvare | În filtrul „Partajate”, rândul rămâne vizibil în timpul dezactivării. La eșec revine starea anterioară și apare reîncercarea pe același rând. Un titlu din cealaltă colecție cu același identificator rămâne independent. |

## Rulare locală pe Mac

Din `ios`, alege un simulator de test în variabila `UDID`. Scenariile P02 folosesc datele demo, verifică opțiunile și închid formularul fără a trimite invitații.

```bash
set -e
: "${UDID:?Alege un simulator iOS de test}"
xcodegen generate
mkdir -p build
out="$(mktemp -d "$PWD/build/c3-family.XXXXXX")"
echo "$out"
xcodebuild test -project KitchenTales.xcodeproj -scheme KitchenTales \
  -destination "id=$UDID" -only-testing:KitchenTalesTests/ProfileTests \
  -resultBundlePath "$out/Profile.xcresult" CODE_SIGNING_ALLOWED=NO
TEST_RUNNER_QA_OUT="$out" xcodebuild test -project KitchenTales.xcodeproj \
  -scheme KitchenTalesQA -destination "id=$UDID" -parallel-testing-enabled NO \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP02_FamilyAndInvite \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP02b_SharingSearch \
  -only-testing:KitchenTalesUITests/ProfileQATests/testP02c_InviteLargeText \
  -resultBundlePath "$out/Family.xcresult" CODE_SIGNING_ALLOWED=NO
```

`ProfileTests` acoperă validarea adreselor, citirea listei, căutarea, vizibilitatea și reîncercarea. Verifică separat capturile și liniile `A11Y` din `qa-log.txt`. Pentru P02c confirmă pe simulator că tema întunecată și categoria AX5 sunt aplicate.

## Verificări manuale rămase

1. Pe iPhone compact și iPad, pornește din Rețete și apoi din Povești. Verifică adrese și titluri lungi, ambele teme, AX3 și AX5. Cu VoiceOver ascultă starea selecției, explicațiile, numele comutatoarelor și erorile.
2. Într-un mediu de test cu răspunsuri controlate, compară încărcarea reușită, lipsa rețelei și un răspuns incomplet. Verifică reîncercarea fără repetarea unei invitații. Verifică separat interfața unui cont fără rol de administrator.
3. Simulează un răspuns lent și o eroare pentru o singură modificare de partajare. Înainte de reîncercare, confirmă valoarea comutatorului și disponibilitatea celorlalte rânduri. După o actualizare care a adus deja valoarea dorită, reîncercarea nu trebuie să mai apară.
4. Verifică și revenirea din tastatură conform [scenariilor Milestone 8](ios-c3-milestone-8.md).
