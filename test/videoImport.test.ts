import { describe, expect, it } from 'vitest'
import { instagramCaption, noRecipeMessage, recipeElsewhere, videoLinkInText } from '../amplify/functions/import-recipe/video'
import { isNoRecipe } from '../amplify/shared/aiUsage'

describe('a video whose caption has no recipe', () => {
  const caption = 'Dacă miroase a Crăciun, sigur sunt cornulețe fragede cu magiun!\nRețetă completă în comentarii 🤗\n\n#cornulete #craciun'

  it('reads the caption from the embed page', () => {
    const html = '<div class="Caption"><a class="CaptionUsername" href="#">cineva</a><br /><br />Cornulețe!<br />Rețetă completă în comentarii<div class="CaptionComments"></div></div>'
    expect(instagramCaption(html)).toBe('Cornulețe!\nRețetă completă în comentarii')
  })
  it('sees that the recipe is in the comments', () => {
    for (const c of [caption, 'Reteta in primul comentariu', 'Full recipe in the comments 👇', 'Ingredientele le găsiți în comentarii.']) expect(recipeElsewhere(c)).toBe('comments')
  })
  it('sees a recipe sent in private or linked in the profile', () => {
    expect(recipeElsewhere('Comentează „REȚETA” și ți-o trimit în privat')).toBe('private')
    expect(recipeElsewhere('Comment RECIPE and I will send it to you')).toBe('private')
    expect(recipeElsewhere('Rețeta e la linkul din bio, în bio')).toBe('bio')
    expect(recipeElsewhere('Full recipe in my bio')).toBe('bio')
  })
  it('does not take a call for comments as the place of the recipe', () => {
    for (const c of ['Spune-mi în comentarii dacă vrei rețeta', 'Ce părere ai? Scrie în comentarii!', 'Let me know in the comments if you try the recipe', '', undefined]) expect(recipeElsewhere(c)).toBeUndefined()
  })
  it('says what to do, and the attempt is given back', () => {
    for (const c of [caption, 'Comentează REȚETA și ți-o trimit', 'Full recipe in my bio', 'Ce bun!']) {
      expect(isNoRecipe(new Error(noRecipeMessage({ platform: 'instagram', url: 'x', caption: c })))).toBe(true)
    }
    expect(noRecipeMessage({ platform: 'instagram', url: 'x', caption })).toContain('comentarii')
  })
})

describe('videoLinkInText', () => {
  it('splits the video link from the recipe pasted with it', () => {
    expect(videoLinkInText('https://www.instagram.com/reel/abc/?x=1\n500 g făină\n200 g unt')).toEqual({ url: 'https://www.instagram.com/reel/abc/?x=1', rest: '500 g făină\n200 g unt' })
  })
  it('leaves other text alone', () => {
    expect(videoLinkInText('500 g făină')).toBeUndefined()
    expect(videoLinkInText('https://www.jamilacuisine.ro/x 500 g făină')).toBeUndefined()
  })
})
