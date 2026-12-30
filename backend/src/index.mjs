import { DynamoDBClient, UpdateItemCommand, GetItemCommand } from "@aws-sdk/client-dynamodb";
import { createHandler } from "./handler.mjs";
import { buildProviders } from "./core.mjs";

const db = new DynamoDBClient({});

const store = {
  /** Atomically adds 1 unless the counter already reached the limit. Returns the new count, or 0 when blocked. */
  async increment(key, limit, ttlSeconds) {
    try {
      const out = await db.send(new UpdateItemCommand({
        TableName: process.env.TABLE_NAME,
        Key: { pk: { S: key } },
        UpdateExpression: "ADD #c :one SET expiresAt = if_not_exists(expiresAt, :exp)",
        ConditionExpression: "attribute_not_exists(#c) OR #c < :limit",
        ExpressionAttributeNames: { "#c": "count" },
        ExpressionAttributeValues: {
          ":one": { N: "1" },
          ":limit": { N: String(limit) },
          ":exp": { N: String(Math.floor(Date.now() / 1000) + ttlSeconds) }
        },
        ReturnValues: "UPDATED_NEW"
      }));
      return Number(out.Attributes?.count?.N ?? 1);
    } catch (err) {
      if (err.name === "ConditionalCheckFailedException") return 0;
      throw err;
    }
  },

  /** Current count without changing it. */
  async get(key) {
    const out = await db.send(new GetItemCommand({
      TableName: process.env.TABLE_NAME,
      Key: { pk: { S: key } }
    }));
    return Number(out.Item?.count?.N ?? 0);
  },

  /** Gives one use back, for example when every AI provider failed. Never goes below zero. */
  async refund(key) {
    try {
      await db.send(new UpdateItemCommand({
        TableName: process.env.TABLE_NAME,
        Key: { pk: { S: key } },
        UpdateExpression: "ADD #c :minus",
        ConditionExpression: "#c > :zero",
        ExpressionAttributeNames: { "#c": "count" },
        ExpressionAttributeValues: { ":minus": { N: "-1" }, ":zero": { N: "0" } }
      }));
    } catch (err) {
      if (err.name !== "ConditionalCheckFailedException") throw err;
    }
  }
};

const config = {
  tokenSecret: process.env.TOKEN_SECRET,
  providers: buildProviders(process.env),
  perDeviceDaily: Number(process.env.PER_DEVICE_DAILY ?? 40),
  globalDaily: Number(process.env.GLOBAL_DAILY ?? 1000),
  registerPerIpPerDay: Number(process.env.REGISTER_PER_IP_DAILY ?? 20)
};

export const handler = createHandler({ store, config });
