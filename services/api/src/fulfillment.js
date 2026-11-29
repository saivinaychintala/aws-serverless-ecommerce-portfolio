import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, UpdateCommand } from "@aws-sdk/lib-dynamodb";
import { nextFulfillmentStatus } from "./domain.js";

const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));

async function fulfill(detail) {
  if (!detail?.orderId || !detail?.userId) throw new Error("OrderPlaced event is missing identifiers");
  const result = await db.send(new UpdateCommand({
    TableName: process.env.ORDERS_TABLE,
    Key: { orderId: detail.orderId },
    UpdateExpression: "SET #status = :fulfilled, fulfilledAt = if_not_exists(fulfilledAt, :now)",
    ConditionExpression: "userId = :userId AND (#status = :pending OR #status = :fulfilled)",
    ExpressionAttributeNames: { "#status": "status" },
    ExpressionAttributeValues: {
      ":userId": detail.userId,
      ":pending": "PENDING_FULFILLMENT",
      ":fulfilled": nextFulfillmentStatus("PENDING_FULFILLMENT"),
      ":now": new Date().toISOString(),
    },
    ReturnValues: "ALL_NEW",
  }));
  return result.Attributes;
}

export async function handler(event) {
  const batchItemFailures = [];
  for (const record of event?.Records ?? []) {
    try {
      const envelope = JSON.parse(record.body ?? "{}");
      const detail = typeof envelope.detail === "string" ? JSON.parse(envelope.detail) : envelope.detail;
      await fulfill(detail);
    } catch (error) {
      console.error("fulfillment record failed", { messageId: record.messageId, name: error?.name });
      batchItemFailures.push({ itemIdentifier: record.messageId });
    }
  }
  return { batchItemFailures };
}
