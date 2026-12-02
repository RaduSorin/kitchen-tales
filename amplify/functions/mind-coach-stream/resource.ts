import { defineFunction } from '@aws-amplify/backend'

// Fallow's chat with Claude, word by word: the same relay as mind-coach (stores nothing of the
// conversation, logs only sizes and timings, counts the monthly messages), but reached through a
// Lambda function URL with response streaming, because AppSync cannot stream an answer. The
// person's Kitchen Tales ID token is checked in the function (see jwt.ts).
export const mindCoachStream = defineFunction({
  name: 'mind-coach-stream',
  entry: './handler.ts',
  runtime: 24,
  timeoutSeconds: 60,
  memoryMB: 512,
  resourceGroupName: 'data',
})
