/**
 * DynamoDB item shape for EN transcript claim/cache (single-table `key` PK):
 *
 * key: VIDEO#<videoId>|TRANSCRIPT#en
 * videoId, language, status ("ready"|"pending"|"missing")
 * claimedBy?, claimExpiresAt? (epoch ms), retryAfter? (epoch ms)
 * lastError?, s3Key?, embeddingStatus? ("none"|"pending"|"ready")
 * isGenerated?, updatedAt (epoch ms)
 *
 * Segments live in S3 at transcripts/{videoId}/en/segments.json
 * Chunk embeddings (matcher): transcripts/{videoId}/en/embeddings/{modelId}.json
 */
import {
  DynamoDBClient,
  ConditionalCheckFailedException,
} from "@aws-sdk/client-dynamodb";
import {
  DynamoDBDocumentClient,
  GetCommand,
  PutCommand,
} from "@aws-sdk/lib-dynamodb";
import {
  S3Client,
  PutObjectCommand,
  GetObjectCommand,
} from "@aws-sdk/client-s3";
import {
  SegmentStore,
  TranscriptRecord,
  TranscriptSegment,
  TranscriptStore,
  transcriptPk,
} from "./claimService";

const TABLE_NAME = process.env.DYNAMODB_TABLE_NAME;
const BUCKET = process.env.TRANSCRIPT_BUCKET_NAME;

function docClient() {
  return DynamoDBDocumentClient.from(
    new DynamoDBClient({ region: process.env.AWS_REGION })
  );
}

function s3() {
  return new S3Client({ region: process.env.AWS_REGION });
}

export class DynamoTranscriptStore implements TranscriptStore {
  constructor(
    private readonly tableName: string = TABLE_NAME || "",
    private readonly client = docClient()
  ) {
    if (!this.tableName) {
      throw new Error("DYNAMODB_TABLE_NAME is required for DynamoTranscriptStore");
    }
  }

  async get(videoId: string, language = "en"): Promise<TranscriptRecord | null> {
    const res = await this.client.send(
      new GetCommand({
        TableName: this.tableName,
        Key: { key: transcriptPk(videoId, language) },
      })
    );
    if (!res.Item) return null;
    const { key: _k, ...rest } = res.Item as TranscriptRecord & { key: string };
    return rest as TranscriptRecord;
  }

  async put(record: TranscriptRecord): Promise<void> {
    await this.client.send(
      new PutCommand({
        TableName: this.tableName,
        Item: {
          key: transcriptPk(record.videoId, record.language),
          ...record,
        },
      })
    );
  }

  async compareAndSet(
    videoId: string,
    language: string,
    predicate: (current: TranscriptRecord | null) => boolean,
    next: TranscriptRecord
  ): Promise<boolean> {
    const current = await this.get(videoId, language);
    if (!predicate(current)) return false;

    // Optimistic: condition that item is still claimable-shaped.
    // If missing: attribute_not_exists(key)
    // If present: status is not ready AND (no active claim OR claim expired)
    const now = next.updatedAt;
    try {
      if (!current) {
        await this.client.send(
          new PutCommand({
            TableName: this.tableName,
            Item: {
              key: transcriptPk(videoId, language),
              ...next,
            },
            ConditionExpression: "attribute_not_exists(#k)",
            ExpressionAttributeNames: { "#k": "key" },
          })
        );
        return true;
      }

      await this.client.send(
        new PutCommand({
          TableName: this.tableName,
          Item: {
            key: transcriptPk(videoId, language),
            ...next,
          },
          ConditionExpression:
            "#status <> :ready AND (attribute_not_exists(retryAfter) OR retryAfter <= :now) AND (attribute_not_exists(claimExpiresAt) OR claimExpiresAt <= :now OR #status <> :pending)",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":ready": "ready",
            ":pending": "pending",
            ":now": now,
          },
        })
      );
      return true;
    } catch (e) {
      if (e instanceof ConditionalCheckFailedException) return false;
      // Some runtimes surface name differently
      if ((e as { name?: string })?.name === "ConditionalCheckFailedException") return false;
      throw e;
    }
  }
}

export class S3SegmentStore implements SegmentStore {
  constructor(
    private readonly bucket: string = BUCKET || "",
    private readonly client = s3()
  ) {
    if (!this.bucket) {
      throw new Error("TRANSCRIPT_BUCKET_NAME is required for S3SegmentStore");
    }
  }

  objectKey(videoId: string, language: string): string {
    return `transcripts/${videoId}/${language}/segments.json`;
  }

  async put(videoId: string, language: string, segments: TranscriptSegment[]): Promise<string> {
    const key = this.objectKey(videoId, language);
    await this.client.send(
      new PutObjectCommand({
        Bucket: this.bucket,
        Key: key,
        Body: JSON.stringify({ videoId, language, segments }),
        ContentType: "application/json",
      })
    );
    return `s3://${this.bucket}/${key}`;
  }

  async get(s3UriOrKey: string): Promise<TranscriptSegment[] | null> {
    let key = s3UriOrKey;
    if (s3UriOrKey.startsWith("s3://")) {
      const without = s3UriOrKey.slice("s3://".length);
      const slash = without.indexOf("/");
      key = without.slice(slash + 1);
    }
    try {
      const res = await this.client.send(
        new GetObjectCommand({ Bucket: this.bucket, Key: key })
      );
      const text = await res.Body?.transformToString();
      if (!text) return null;
      const parsed = JSON.parse(text);
      return parsed.segments ?? null;
    } catch {
      return null;
    }
  }
}

export function createProductionStores(): {
  transcriptStore: TranscriptStore;
  segmentStore: SegmentStore;
} | null {
  if (!TABLE_NAME || !BUCKET) return null;
  return {
    transcriptStore: new DynamoTranscriptStore(),
    segmentStore: new S3SegmentStore(),
  };
}
