// The Profile pages' titles, apart from the pages themselves, so the top bar can name the page
// without loading the whole Profile (it loads only when opened).
export const PROFILE_TITLES: Record<string, string> = {
  familie: 'Familie și partajare',
  preferinte: 'Bucătărie și povești',
  telefon: 'Pe acest telefon',
  copil: 'Copilul',
  persoane: 'Persoane',
  invita: 'Invită pe cineva',
  partajare: 'Ce partajez',
  spatiu: 'Numele spațiului',
  bucatarie: 'Bucătăria mea',
  mancare: 'Ce mâncăm',
  voce: 'Vocea poveștilor',
  offline: 'Povești fără internet',
  raft: 'Raftul cu povești',
  ragaz: 'Răgaz',
  clasor: 'Pașaportul meu',
}

/** The Profile page's title, shown in the top bar instead of the Rețete / Povești switch. */
export function profileTitle(pathname: string, childName?: string) {
  const page = pathname.split('/')[2]
  if (!page) return 'Profil'
  if (page === 'copil' && childName) return childName
  return PROFILE_TITLES[page] ?? 'Profil'
}
