import { BedrockRuntimeClient, ConverseCommand } from '@aws-sdk/client-bedrock-runtime'
import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3'
import { countAi, refundAi } from '../../shared/aiUsage'
import { newFilePath } from '../../shared/files'
import { runJob } from '../../shared/jobResult'
import { spaceOf } from '../../shared/spaces'
import { apiKey, makePicture } from '../../shared/openai'
import { DAY, NIGHT } from './references'
import { imagePrompt, SCENE_SYSTEM, sceneBrief } from './style'

const bedrock = new BedrockRuntimeClient({})
const s3 = new S3Client({})

const BUCKET = process.env.KITCHEN_TALES_FILES_BUCKET_NAME!
const MODEL_ID = process.env.MODEL_ID!
const IMAGE_MODEL = process.env.OPENAI_IMAGE_MODEL!

type CoverEvent = {
  arguments: { jobId?: string | null; title?: string | null; text?: string | null }
  identity?: { groups?: string[] | null } | null
}

// Only this description goes to OpenAI: the story itself and the child's name stay in AWS.
async function describeScene(title: string, text?: string | null) {
  const res = await bedrock.send(new ConverseCommand({
    modelId: MODEL_ID,
    system: [{ text: SCENE_SYSTEM }],
    messages: [{ role: 'user', content: [{ text: sceneBrief(title, text) }] }],
    inferenceConfig: { maxTokens: 300, temperature: 0.7 },
  }))
  const scene = res.output?.message?.content?.map((c) => c.text ?? '').join('').trim()
  if (!scene) throw new Error('Nu am putut desena coperta. Încearcă din nou.')
  return scene
}

async function draw(title: string, text: string | null | undefined, space: string | undefined) {
  const key = apiKey()
  if (!key) throw new Error('Cheia OpenAI nu este setată încă (secretul OPENAI_API_KEY din Amplify).')
  if (!title) throw new Error('Povestea are nevoie de un titlu.')
  await countAi(s3, BUCKET, space, 'cover')
  try {
    const image = await makePicture(key, IMAGE_MODEL, {
      prompt: imagePrompt(await describeScene(title, text)),
      size: '1024x1024',
      references: [{ name: 'day', data: DAY }, { name: 'night', data: NIGHT }],
      timeoutMs: 130_000,
    })
    const coverKey = newFilePath('story-covers', space, 'jpg')
    await s3.send(new PutObjectCommand({ Bucket: BUCKET, Key: coverKey, Body: image, ContentType: 'image/jpeg' }))
    return { coverKey }
  } catch (err) {
    // No picture came out, so it does not count against the month.
    await refundAi(s3, BUCKET, space, 'cover').catch(() => undefined)
    throw err
  }
}

// startStoryCover: draws the picture and stores it. The app puts it on the story, and only on one
// that has no cover.
export const handler = async (event: CoverEvent) => {
  const { title, text } = event.arguments
  await runJob(s3, BUCKET, event, () => draw((title ?? '').trim(), text, spaceOf(event.identity?.groups)))
  return { success: true }
}
