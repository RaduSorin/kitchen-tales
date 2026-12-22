import { defineBackend } from '@aws-amplify/backend'
import { Stack } from 'aws-cdk-lib'
import { Policy, PolicyStatement, Role, ServicePrincipal } from 'aws-cdk-lib/aws-iam'
import { FunctionUrlAuthType, InvokeMode } from 'aws-cdk-lib/aws-lambda'
import { importRecipe } from './functions/import-recipe/resource'
import { generateStory } from './functions/generate-story/resource'
import { findCover } from './functions/find-cover/resource'
import { storyCover } from './functions/story-cover/resource'
import { family } from './functions/family/resource'
import { timerAlarm } from './functions/timer-alarm/resource'
import { files } from './functions/files/resource'
import { mindPush } from './functions/mind-push/resource'
import { mindCoach } from './functions/mind-coach/resource'
import { mindCoachStream } from './functions/mind-coach-stream/resource'
import { clientLog } from './functions/client-log/resource'
import { FILE_PREFIXES, MIND_PREFIX } from './shared/files'
import { IMAGE_MODEL_ID, IMAGE_MODEL_REGION, MODEL_ID } from './shared/model'
import { JOB_PREFIX } from './shared/jobs'
import { auth } from './auth/resource'
import { data } from './data/resource'
import { storage } from './storage/resource'

const backend = defineBackend({ auth, data, storage, importRecipe, generateStory, findCover, storyCover, family, timerAlarm, files, mindPush, mindCoach, mindCoachStream, clientLog })

// Invite-only: nobody can create an account from the app.
// Family members invite each other from Settings (see functions/family).
// Merge rather than replace, so the invitation email template from auth/resource.ts is kept.
const cfnUserPool = backend.auth.resources.cfnResources.cfnUserPool
cfnUserPool.adminCreateUserConfig = {
  ...(cfnUserPool.adminCreateUserConfig as object | undefined),
  allowAdminCreateUserOnly: true,
}

// The Fallow iPhone app signs in with the same email and password (USER_PASSWORD_AUTH over TLS,
// then refresh tokens) to reach Răgaz's Claude (mindCoach). The web app keeps using SRP.
const cfnUserPoolClient = backend.auth.resources.cfnResources.cfnUserPoolClient
cfnUserPoolClient.explicitAuthFlows = [...new Set([
  ...(cfnUserPoolClient.explicitAuthFlows ?? []),
  'ALLOW_USER_SRP_AUTH', 'ALLOW_REFRESH_TOKEN_AUTH', 'ALLOW_USER_PASSWORD_AUTH',
])]

// These functions call Claude on Amazon Bedrock through the EU
// cross-region inference profile, which routes to the model in EU regions.
const modelName = MODEL_ID.replace(/^eu\./, '')
const invokeClaude = new PolicyStatement({
  actions: ['bedrock:InvokeModel'],
  resources: [
    `arn:aws:bedrock:*:*:inference-profile/${MODEL_ID}`,
    `arn:aws:bedrock:*::foundation-model/${modelName}`,
  ],
})
backend.importRecipe.resources.lambda.addToRolePolicy(invokeClaude)
// Recipe photos (Stable Image Core in us-west-2).
backend.importRecipe.resources.lambda.addToRolePolicy(new PolicyStatement({
  actions: ['bedrock:InvokeModel'],
  resources: [`arn:aws:bedrock:${IMAGE_MODEL_REGION}::foundation-model/${IMAGE_MODEL_ID}`],
}))
backend.generateStory.resources.lambda.addToRolePolicy(invokeClaude)
backend.storyCover.resources.lambda.addToRolePolicy(invokeClaude)
backend.generateStory.resources.lambda.addToRolePolicy(
  new PolicyStatement({ actions: ['polly:SynthesizeSpeech'], resources: ['*'] }),
)

// Voice dictation on the Add recipe screens: the browser streams microphone audio
// straight to Amazon Transcribe (Romanian) with the signed-in user's credentials.
backend.auth.resources.authenticatedUserIamRole.addToPrincipalPolicy(new PolicyStatement({
  actions: ['transcribe:StartStreamTranscriptionWebSocket', 'transcribe:StartStreamTranscription'],
  resources: ['*'],
}))

// Cooking timer alarms: the function makes a one-time EventBridge Scheduler schedule per running
// timer, which invokes the same function at the end time to send the push notification.
const alarmFn = backend.timerAlarm.resources.lambda
const alarmStack = Stack.of(alarmFn)
const schedulerRole = new Role(alarmStack, 'TimerAlarmSchedulerRole', { assumedBy: new ServicePrincipal('scheduler.amazonaws.com') })
// A separate policy (not inline on the role), so the role does not depend on the function
// while the function's environment points at the role.
new Policy(alarmStack, 'TimerAlarmInvoke', {
  roles: [schedulerRole],
  statements: [new PolicyStatement({ actions: ['lambda:InvokeFunction'], resources: [alarmFn.functionArn, `${alarmFn.functionArn}:*`] })],
})
backend.timerAlarm.addEnvironment('SCHEDULER_ROLE_ARN', schedulerRole.roleArn)
alarmFn.addToRolePolicy(new PolicyStatement({
  actions: ['scheduler:CreateSchedule', 'scheduler:DeleteSchedule'],
  resources: [`arn:aws:scheduler:${alarmStack.region}:${alarmStack.account}:schedule/default/kt-*`],
}))
alarmFn.addToRolePolicy(new PolicyStatement({ actions: ['iam:PassRole'], resources: [schedulerRole.roleArn] }))

// Files: the files function is the app's only way to the bucket. It reads the Story and Recipe
// rows to check who may read a file, and signs links to read, upload and delete.
const filesFn = backend.files.resources.lambda
const bucket = backend.storage.resources.bucket
backend.files.addEnvironment('BUCKET_NAME', bucket.bucketName)
filesFn.addToRolePolicy(new PolicyStatement({
  actions: ['s3:GetObject', 's3:PutObject', 's3:DeleteObject'],
  resources: [...FILE_PREFIXES, MIND_PREFIX].map((p) => `${bucket.bucketArn}/${p}/*`),
}))
// Răgaz backups: listing lets a missing backup answer 404 (not found) instead of 403.
filesFn.addToRolePolicy(new PolicyStatement({
  actions: ['s3:ListBucket'],
  resources: [bucket.bucketArn],
  conditions: { StringLike: { 's3:prefix': [`${MIND_PREFIX}/*`] } },
}))
for (const [model, env] of [['Story', 'STORY_TABLE'], ['Recipe', 'RECIPE_TABLE']] as const) {
  const table = backend.data.resources.tables[model]
  backend.files.addEnvironment(env, table.tableName)
  filesFn.addToRolePolicy(new PolicyStatement({ actions: ['dynamodb:BatchGetItem', 'dynamodb:GetItem'], resources: [table.tableArn] }))
}

// Răgaz reminders: the mind-push function keeps each person's reminder settings in
// mind/<sub>/push.json and makes one recurring schedule per rhythm (ktm-<sub>-<rhythm>), which
// invokes it at that time. Same pattern as the cooking timers above.
const mindFn = backend.mindPush.resources.lambda
const mindStack = Stack.of(mindFn)
backend.mindPush.addEnvironment('BUCKET_NAME', bucket.bucketName)
mindFn.addToRolePolicy(new PolicyStatement({ actions: ['s3:GetObject', 's3:PutObject', 's3:DeleteObject'], resources: [`${bucket.bucketArn}/${MIND_PREFIX}/*`] }))
// Listing lets a missing settings file answer "no such key" instead of "access denied".
mindFn.addToRolePolicy(new PolicyStatement({ actions: ['s3:ListBucket'], resources: [bucket.bucketArn], conditions: { StringLike: { 's3:prefix': [`${MIND_PREFIX}/*`] } } }))
const mindSchedulerRole = new Role(mindStack, 'MindPushSchedulerRole', { assumedBy: new ServicePrincipal('scheduler.amazonaws.com') })
new Policy(mindStack, 'MindPushInvoke', {
  roles: [mindSchedulerRole],
  statements: [new PolicyStatement({ actions: ['lambda:InvokeFunction'], resources: [mindFn.functionArn, `${mindFn.functionArn}:*`] })],
})
backend.mindPush.addEnvironment('SCHEDULER_ROLE_ARN', mindSchedulerRole.roleArn)
mindFn.addToRolePolicy(new PolicyStatement({
  actions: ['scheduler:CreateSchedule', 'scheduler:UpdateSchedule', 'scheduler:DeleteSchedule', 'scheduler:GetSchedule'],
  resources: [`arn:aws:scheduler:${mindStack.region}:${mindStack.account}:schedule/default/ktm-*`],
}))
mindFn.addToRolePolicy(new PolicyStatement({ actions: ['iam:PassRole'], resources: [mindSchedulerRole.roleArn] }))

// Răgaz's optional Claude: the same model as the rest of the app, and the monthly message count
// in mind/<sub>/usage.json.
const coachFn = backend.mindCoach.resources.lambda
coachFn.addToRolePolicy(invokeClaude)
backend.mindCoach.addEnvironment('BUCKET_NAME', bucket.bucketName)
coachFn.addToRolePolicy(new PolicyStatement({ actions: ['s3:GetObject', 's3:PutObject'], resources: [`${bucket.bucketArn}/${MIND_PREFIX}/*`] }))
coachFn.addToRolePolicy(new PolicyStatement({ actions: ['s3:ListBucket'], resources: [bucket.bucketArn], conditions: { StringLike: { 's3:prefix': [`${MIND_PREFIX}/*`] } } }))

// Fallow's chat, word by word: the same model and monthly count, reached through a function URL
// with response streaming (AppSync cannot stream). The URL is public; the function itself checks
// the Kitchen Tales ID token (functions/mind-coach-stream/jwt.ts). Fallow has the URL in
// CoachConfig; it is also in amplify_outputs.json under custom.mindCoachStreamUrl.
const streamFn = backend.mindCoachStream.resources.lambda
streamFn.addToRolePolicy(new PolicyStatement({
  actions: ['bedrock:InvokeModelWithResponseStream'],
  resources: invokeClaude.resources,
}))
backend.mindCoachStream.addEnvironment('BUCKET_NAME', bucket.bucketName)
backend.mindCoachStream.addEnvironment('USER_POOL_ID', backend.auth.resources.userPool.userPoolId)
backend.mindCoachStream.addEnvironment('USER_POOL_CLIENT_ID', backend.auth.resources.userPoolClient.userPoolClientId)
streamFn.addToRolePolicy(new PolicyStatement({ actions: ['s3:GetObject', 's3:PutObject'], resources: [`${bucket.bucketArn}/${MIND_PREFIX}/*`] }))
streamFn.addToRolePolicy(new PolicyStatement({ actions: ['s3:ListBucket'], resources: [bucket.bucketArn], conditions: { StringLike: { 's3:prefix': [`${MIND_PREFIX}/*`] } } }))
const streamUrl = streamFn.addFunctionUrl({ authType: FunctionUrlAuthType.NONE, invokeMode: InvokeMode.RESPONSE_STREAM })
backend.addOutput({ custom: { mindCoachStreamUrl: streamUrl.url } })

// Long AI work runs in the background (async mutations, see amplify/shared/jobs.ts). A failed run
// already tells the app why (it writes the error), so Lambda must not run it again: that would
// write and narrate the same story twice and charge Bedrock, ElevenLabs and OpenAI twice.
for (const fn of [backend.importRecipe, backend.generateStory, backend.storyCover]) fn.resources.lambda.configureAsyncInvoke({ retryAttempts: 0 })
// The outcome files are read once and deleted by the app; whatever is left (the app was closed)
// goes after a day (the rule is with the backup rules below).

// Backups. The family's recipes and recorded stories cannot be made again, so every table keeps
// point-in-time recovery (any second of the last 35 days can be restored) and the bucket keeps a
// deleted or replaced file for 30 days before it is really gone.
for (const table of Object.values(backend.data.resources.cfnResources.amplifyDynamoDbTables)) {
  table.pointInTimeRecoveryEnabled = true
}
const cfnBucket = backend.storage.resources.cfnResources.cfnBucket
cfnBucket.versioningConfiguration = { status: 'Enabled' }
// One list of rules for the bucket: old versions go after 30 days, AI job outcomes after a day.
cfnBucket.lifecycleConfiguration = {
  rules: [{ id: 'ai-job-outcomes', status: 'Enabled', prefix: `${JOB_PREFIX}/`, expirationInDays: 1 }, {
    id: 'keep-old-versions-30-days',
    status: 'Enabled',
    noncurrentVersionExpiration: { noncurrentDays: 30 },
    expiredObjectDeleteMarker: true,
    abortIncompleteMultipartUpload: { daysAfterInitiation: 7 },
  }],
}
