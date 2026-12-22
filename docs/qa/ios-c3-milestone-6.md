# C3 · Milestone 6 · Stări și accesibilitate

Referința este [inventarul C3](ios-c3-milestone-1.md). Scenariile de mai jos descriu rezultatele așteptate pentru versiunea de după Milestone 5 (`9b33583`). Verificarea statică nu confirmă rezultatele de pe dispozitiv.

## Reguli de afișare

| Situație | Rezultat așteptat |
| --- | --- |
| Prima încărcare, fără date | Indicator de progres. Niciun mesaj care sugerează că lista este goală. |
| Răspuns valid cu zero elemente | Lista veche se golește. Apare explicația potrivită colecției. |
| Cerere eșuată, cu date locale | Rândurile rămân accesibile. Mesajul identifică secțiunea afectată și oferă „Reîncearcă”. |
| Cerere eșuată, fără date locale | Apare mesajul de eroare cu reîncercare. Un plan indisponibil nu trebuie interpretat ca o zi liberă. |
| Răspunsuri parțiale | Planul, cumpărăturile, istoricul, dosarele și marcajele pentru favorite partajate se actualizează separat. O cerere eșuată păstrează copia acelei liste. Favoritele vechi nu pot readuce o poveste care lipsește din noul răspuns. |
| Căutare în Toate | Rezultatele disponibile apar chiar dacă cealaltă colecție nu s-a încărcat. Mesajul global fără rezultate așteaptă ambele colecții. |

Reîncercarea unei colecții reia citirea datelor. Nu repetă o modificare a coșului sau o generare. Reîncercarea importului din editor este o acțiune separată și folosește sursa din formular.

## Scenarii native pregătite

| Scenariu | Verificare |
| --- | --- |
| `RecipesQATests.testR01c_UnplannedDay` | Fără preparat planificat și fără sesiune de gătit, Acasă oferă calendarul, ideile disponibile și lista de cumpărături. Cu o sesiune neterminată, verifică separat că reluarea rămâne prioritară. |
| `RecipesQATests.testR07b_ImportRecovery` | După un import eșuat, linkul rămâne editabil. În demo nu există server, deci și a doua încercare trebuie să păstreze sursa. |
| `SystemQATests.testX05_LargeText` | AX5, inclusiv formularul de import, cardul de partajare, profilul, autentificarea și playerul. |
| `SystemQATests.testX05b_MidAccessibilityText` | AX3 pentru rețetă, gătit, cumpărături și player. |
| `DesignTests`, `EditorTests`, `ManageTests` | Stările de încărcare, contrastul culorilor rezolvate în ambele teme, trecerea de la link la text local și identificarea ultimului dosar permis. |

## De verificat pe iOS

1. Rulează pe un iPhone compact, unul cu Dynamic Island și iPad. Compară identic în ambele teme. Confirmă dimensiunea de text aplicată efectiv. Citește și liniile `A11Y` din jurnal. Testele existente înregistrează constatările auditului separat de eșecurile funcționale.
2. Verifică pe iOS 18 și 26.1 sau mai nou combinația dintre tastatură, mini-player și bara de adăugare în coș. Cu VoiceOver verifică anunțul erorii de import, editarea sursei, reîncercarea și revenirea la metodele de import.
3. Cu date de test, întrerupe doar citirea listei de cumpărături. Compară conținutul înainte și după reîncercare. Repetă cu planul, istoricul, dosarele și favoritele partajate. Verifică separat răspunsul valid cu o listă goală.
4. Într-un profil de test, lasă un singur dosar permis. Deschide confirmarea de ștergere și anulează. Verifică menținerea restricției. Confirmarea explicită a ștergerii ar elimina ultima restricție, deoarece selecția goală permite toate dosarele.
5. În aplicația gazdă verifică extensia de partajare cu un titlu lung, apoi cu o sursă indisponibilă. Captura demo a cardului nu verifică extensia reală.
6. Verifică manual contrastul peste fotografii deschise, texturi și materiale translucide. Repetă cu contrast sporit, transparență redusă și mișcare redusă.
