import { DynamoDBClient, UpdateItemCommand } from "@aws-sdk/client-dynamodb";
import { createHandler } from "./handler.mjs";

const db = new DynamoDBClient({});

const store = {
  /** Atomically adds 1 unless the counter already reached the limit. */
  async increment(key, limit, ttlSeconds) {
    try {
      await db.send(new UpdateItemCommand({
        TableName: process.env.TABLE_NAME,
        Key: { pk: { S: key } },
        UpdateExpression: "ADD #c :one SET expiresAt = if_not_exists(expiresAt, :exp)",
        ConditionExpression: "attribute_not_exists(#c) OR #c < :limit",
        ExpressionAttributeNames: { "#c": "count" },
        ExpressionAttributeValues: {
          ":one": { N: "1" },
          ":limit": { N: String(limit) },
          ":exp": { N: String(Math.floor(Date.now() / 1000) + ttlSeconds) }
        }
      }));
      return true;
    } catch (err) {
      if (err.name === "ConditionalCheckFailedException") return false;
      throw err;
    }
  }
};

const config = {
  tokenSecret: process.env.TOKEN_SECRET,
  upstreamUrl: process.env.UPSTREAM_URL,
  upstreamKey: process.env.UPSTREAM_KEY,
  upstreamModel: process.env.UPSTREAM_MODEL,
  perDeviceDaily: Number(process.env.PER_DEVICE_DAILY ?? 40),
  globalDaily: Number(process.env.GLOBAL_DAILY ?? 1000),
  registerPerIpPerDay: Number(process.env.REGISTER_PER_IP_DAILY ?? 20)
};

export const handler = createHandler({ store, config });
