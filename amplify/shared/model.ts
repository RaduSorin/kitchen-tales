// Claude model on Amazon Bedrock, via the EU cross-region inference profile.
// Newer models can be swapped in here once they are enabled on the account.
export const MODEL_ID = 'eu.anthropic.claude-sonnet-4-6'

// Story covers and recipe photos: OpenAI's image model, called directly (shared/openai.ts).
export const OPENAI_IMAGE_MODEL = 'gpt-image-2.6-sunburst'

// Recipe photos for older app versions, or while there is no OpenAI key: Stable Image Core, only available in us-west-2 for this account.
export const IMAGE_MODEL_ID = 'stability.stable-image-core-v1:1'
export const IMAGE_MODEL_REGION = 'us-west-2'
