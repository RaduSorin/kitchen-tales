import { defineFunction, secret } from '@aws-amplify/backend'
import { MODEL_ID } from '../../shared/model'

// Draws a cover for a story that has none: Claude picks the scene from the story, OpenAI's image
// model paints it in the app's own style (style.ts). It takes about half a minute, so it only runs
// as an async job (amplify/shared/jobs.ts).
// The OpenAI key is an Amplify secret: Amplify console > Hosting > Secrets > OPENAI_API_KEY.
export const storyCover = defineFunction({
  name: 'story-cover',
  entry: './handler.ts',
  runtime: 24,
  timeoutSeconds: 180,
  memoryMB: 512,
  environment: {
    MODEL_ID,
    OPENAI_API_KEY: secret('OPENAI_API_KEY'),
    OPENAI_IMAGE_MODEL: 'gpt-image-2.6-sunburst',
  },
})
