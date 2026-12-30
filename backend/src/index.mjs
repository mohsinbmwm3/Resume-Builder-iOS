import {
  DynamoDBClient, UpdateItemCommand, GetItemCommand, PutItemCommand, DeleteItemCommand, QueryCommand
} from "@aws-sdk/client-dynamodb";
import { marshall, unmarshall } from "@aws-sdk/util-dynamodb";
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

const DATA = () => process.env.DATA_TABLE;

/** Accounts and synced documents. Only turned on when DATA_TABLE is set. */
const dataDb = {
  async get(pk, sk) {
    const out = await db.send(new GetItemCommand({ TableName: DATA(), Key: marshall({ pk, sk }) }));
    return out.Item ? unmarshall(out.Item) : null;
  },
  async put(item) {
    await db.send(new PutItemCommand({ TableName: DATA(), Item: marshall(item, { removeUndefinedValues: true }) }));
  },
  async delete(pk, sk) {
    await db.send(new DeleteItemCommand({ TableName: DATA(), Key: marshall({ pk, sk }) }));
  },
  /** Writes a document unless the stored copy has a newer updatedAt. Returns false when it was newer. */
  async putDocIfNotOlder(item) {
    try {
      await db.send(new PutItemCommand({
        TableName: DATA(),
        Item: marshall(item, { removeUndefinedValues: true }),
        ConditionExpression: "attribute_not_exists(pk) OR updatedAt <= :u",
        ExpressionAttributeValues: marshall({ ":u": item.updatedAt })
      }));
      return true;
    } catch (err) {
      if (err.name === "ConditionalCheckFailedException") return false;
      throw err;
    }
  },
  /** Adds to a number on an item unless the result would pass max. */
  async addCapped(pk, sk, field, n, max) {
    try {
      await db.send(new UpdateItemCommand({
        TableName: DATA(), Key: marshall({ pk, sk }),
        UpdateExpression: "ADD #f :n",
        ConditionExpression: "attribute_exists(pk) AND (attribute_not_exists(#f) OR #f < :max)",
        ExpressionAttributeNames: { "#f": field },
        ExpressionAttributeValues: marshall({ ":n": n, ":max": max })
      }));
      return true;
    } catch (err) {
      if (err.name === "ConditionalCheckFailedException") return false;
      throw err;
    }
  },
  /** Items for one user's index, ordered by rev, strictly after `after`. */
  async queryRev(gsi1pk, after, limit) {
    const out = await db.send(new QueryCommand({
      TableName: DATA(), IndexName: "byRev", Limit: limit,
      KeyConditionExpression: "gsi1pk = :p AND gsi1sk > :a",
      ExpressionAttributeValues: marshall({ ":p": gsi1pk, ":a": after }),
      ScanIndexForward: true
    }));
    return (out.Items ?? []).map(unmarshall);
  },
  /** Removes every item that shares a partition key. */
  async deleteAll(pk) {
    let start;
    do {
      const out = await db.send(new QueryCommand({
        TableName: DATA(), KeyConditionExpression: "pk = :p", ProjectionExpression: "pk, sk",
        ExpressionAttributeValues: marshall({ ":p": pk }), ExclusiveStartKey: start
      }));
      for (const item of out.Items ?? []) await db.send(new DeleteItemCommand({ TableName: DATA(), Key: item }));
      start = out.LastEvaluatedKey;
    } while (start);
  }
};

const list = (v) => (v ?? "").split(",").map((s) => s.trim()).filter(Boolean);

const config = {
  tokenSecret: process.env.TOKEN_SECRET,
  providers: buildProviders(process.env),
  perDeviceDaily: Number(process.env.PER_DEVICE_DAILY ?? 40),
  globalDaily: Number(process.env.GLOBAL_DAILY ?? 1000),
  registerPerIpPerDay: Number(process.env.REGISTER_PER_IP_DAILY ?? 20),
  perUserDaily: Number(process.env.PER_USER_DAILY ?? 150),
  authPerIpDaily: Number(process.env.AUTH_PER_IP_DAILY ?? 100),
  syncPerUserDaily: Number(process.env.SYNC_PER_USER_DAILY ?? 2000),
  appleAudiences: list(process.env.APPLE_AUDIENCES),
  googleAudiences: list(process.env.GOOGLE_AUDIENCES)
};

export const handler = createHandler({ store, db: process.env.DATA_TABLE ? dataDb : undefined, config });
