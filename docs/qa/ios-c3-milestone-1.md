# C3 · Primul milestone iOS

Baza de comparație este commitul local `739ead6786b4e069b699dc85215c647aa160ee0a`. Pe branch-ul `codex/ios-redesign-c3`, prima livrare acoperă navigarea și cele trei destinații principale. Datele vin din modelele existente. Fotografiile și titlurile din planșă sunt exemple de compoziție.

![Conceptul C3 pentru Acasă, Rețete și Povești](ios-c3-concept.png)

## 0 · Inventar și verificări de regresie

Planșa este referința vizuală din concept. Capturile native dinainte și după schimbare sunt încă de obținut pe același simulator, cu aceleași date demo și aceeași dimensiune de text. Pe Windows verificarea statică de bază a cuprins 141 de fișiere Swift și cinci targeturi. Nu există un rezultat Xcode sau VoiceOver pentru acest branch.

| Punct de intrare anterior | Traseu C3 și acțiuni de păstrat | Stări de verificat | Scenariu QA |
|---|---|---|---|
| Acasă din caiet | Acasă → rețetă, gătit, idei, categorii, profil | Gătit întrerupt, azi fără plan, fără fotografie, o singură rețetă, rețetă fără pași | R01, R02, R03 |
| Filele Săptămâna și Listă | Acasă → Săptămâna mea → rețetă sau listă. Acasă → Cumpărături | Mâine liber, mai multe feluri, rânduri comasate, coș gol, întoarcere din listă | R04, R05, X01 |
| Rețete | Rețete → căutare, filtre, sortare, favorite, afișare, adăugare și editare | Grilă, listă, revistă, categorii, fără rezultate, timp necunoscut, rețete partajate | R06, R07 |
| Căutare | Lupa din Acasă sau Povești pornește în domeniul filei. Selectorul păstrează căutarea în ambele domenii | Diacritice, ingrediente, teme diferite, tastatură, zero rezultate | R01, S01 |
| Cartea de seară | Povești → continuare, ascultări recente, recomandări, coadă, dosare, rutină | Progres parțial, durată necunoscută, copertă lipsă, fără istoric | S01, S02, S07 |
| Bibliotecă, Favorite, Adaugă | Povești → Bibliotecă → dosar → detaliu. Favorite și + sunt accesibile de pe pagina principală | Dosare goale, salvate local, căutare, adăugare, revenire după schimbarea filei | S03, S04, S05 |
| Player | Mini-player pe fiecare filă → redare, pauză, înapoi 15 s, închidere și redeschidere | Redare activă sau oprită, coadă, mod compact, text mare, tastatură | S02, X01 |
| Modul copil | Doar Povești, Favorite, Bibliotecă și Caută. Surpriză pornește direct o poveste | Dosare permise, album, PIN, limită de timp, relansare, blocarea linkurilor către bucătărie | S06, X01 |
| Profil și sistem | Inițială → profil, preferințe, familie, insigne, catalog. Siri, Spotlight, scurtături și widgeturi folosesc comenzile existente | Cont demo, restaurare, import, autentificare, link spre o rețetă inexistentă | P01–P07, X01–X06 |

Pentru toate cele trei file se verifică încărcarea, conținutul gol, eroarea cu reîncercare, copia de pe telefon și actualizarea manuală. Ecranele de detaliu, editare, gătit, plan, coș, biblioteca completă, playerul mare și profilul rămân pentru etapele următoare. În acest milestone primesc legături și componente comune.

## 1 · Sistem vizual

- `Design/Theme.swift` și `Design/AppFont.swift` definesc culorile adaptive, titlurile și corpul de text. `Design/FamilyDesign.swift` reunește paletele, suprafețele, antetul cu imagine, comenzile rotunde, scurtăturile, bifele, filtrele și avertizarea pentru copia locală.
- Grila folosește margini de 20 pt și intervale de 12 pt. La dimensiunile de accesibilitate cardurile trec pe o coloană, iar comenzile pot coborî sub text. Ținta pentru controale este de minimum 44 × 44 pt.
- Desenul C3 din `FamilyPatterns.imageset` este separat în două dale la încărcare. Granulația și desenul dispar la contrast sporit sau transparență redusă. Reduce Motion oprește micșorarea la apăsare.
- Catalogul din profil permite compararea componentelor în ambele teme. Biblioteca și detaliile audio păstrează fundalul de noapte. Mini-playerul folosește accesoriul de sistem de la iOS 26.1 și o zonă rezervată deasupra filelor pe versiunile anterioare sau la text de accesibilitate.

## 2 · Reguli de navigare și date

Fiecare filă are propriul traseu. O comandă către listă sau săptămână selectează Acasă și înlocuiește traseul acesteia. O comandă către o rețetă selectează Rețete. Modul copil montează separat interfața de ascultare. Un mini-player activ poate rămâne vizibil în bucătărie.

Filtrul Rapide include duratele cunoscute între 1 și 30 de minute. Ascultate recent folosește identificatorii locali ai poveștilor pornite, în ordine inversă, limitați la biblioteca vizibilă. Fiecare reluare mută identificatorul la finalul listei existente. Înainte de C3 se salva doar prima pornire a fiecărei povești, deci ordinea reluărilor istorice nu poate fi reconstruită. Adăugate recent rămâne o secțiune distinctă.

## Verificări locale

Verificarea statică a proiectului cu scriptul existent a inclus 142 de fișiere Swift și cinci targeturi. Pentru citirea configurației YAML am folosit parserul local Node, deoarece PyYAML lipsește pe acest calculator. Am verificat și formatul resurselor, delimitatorii din fișierele Swift modificate și corespondența culorilor de lansare cu tema. Dintre cele 26 de perechi de culori uniforme verificate pentru text și fundal, raportul minim calculat a fost 6,05 la 1. Calculul nu acoperă texturile, fotografiile și materialele translucide.

## Validarea nativă rămasă

1. Generează proiectul cu XcodeGen pe macOS. Rulează buildul, `KitchenTalesTests` și scenariile QA de mai sus. Pentru comparație folosește lansările demo `-demo YES -area recipes -tab home`, `-demo YES -area recipes -tab recipes` și `-demo YES -area stories -tab home`.
2. Compară pe iPhone mic și standard, în ambele teme, la text normal și AX5. Verifică imaginile foarte luminoase, decupajul coperților, bara de stare și ultimul rând cu mini-player și tastatură.
3. Cu VoiceOver verifică ordinea focalizării, acțiunile distincte pentru deschidere și inimă, etichetele de progres și întoarcerea dintr-un dosar. Repetă cu contrast sporit, transparență redusă și mișcare redusă.
4. Verifică separat pe iOS 18 și 26.1 sau mai nou. Compară starea inițială, închiderea și revenirea în player, schimbarea filelor și accesul din linkuri în modul copil.
