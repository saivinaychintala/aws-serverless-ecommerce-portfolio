import { randomUUID } from "node:crypto";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import {
  BatchGetCommand,
  DynamoDBDocumentClient,
  GetCommand,
  TransactWriteCommand,
} from "@aws-sdk/lib-dynamodb";
import { createOrderRecords, priceCart, validateCartItems } from "./domain.js";
import { authenticatedUserId, errorResponse, response } from "./http.js";

const db = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});

async function findExistingOrder(userId, idempotencyKey) {
  const key = `IDEMP#${userId}#${idempotencyKey}`;
  const idempotency = await db.send(new GetCommand({
    TableName: process.env.ORDERS_TABLE,
    Key: { orderId: key },
  }));
  if (!idempotency.Item?.targetOrderId) return undefined;
  const order = await db.send(new GetCommand({
    TableName: process.env.ORDERS_TABLE,
    Key: { orderId: idempotency.Item.targetOrderId },
  }));
  return order.Item;
}

async function createOrder(event, userId) {
  const idempotencyKey = event?.headers?.["idempotency-key"] ?? event?.headers?.["Idempotency-Key"];
  if (typeof idempotencyKey !== "string" || idempotencyKey.length < 8 || idempotencyKey.length > 128) {
    return response(400, { error: "Idempotency-Key header is required (8 to 128 characters)" });
  }

  const existing = await findExistingOrder(userId, idempotencyKey);
  if (existing) return response(200, { order: existing, replayed: true });

  const cartResult = await db.send(new GetCommand({
    TableName: process.env.CARTS_TABLE,
    Key: { userId },
  }));
  if (!cartResult.Item?.items?.length) return response(400, { error: "Cart is empty" });
  const cartItems = validateCartItems(cartResult.Item.items);
  const productKeys = cartItems.map(({ productId }) => ({ productId }));
  const productsResult = await db.send(new BatchGetCommand({
    RequestItems: {
      [process.env.PRODUCTS_TABLE]: { Keys: productKeys },
    },
  }));
  const productsById = new Map((productsResult.Responses?.[process.env.PRODUCTS_TABLE] ?? [])
    .map((product) => [product.productId, product]));
  const items = priceCart(cartItems, productsById);
  const records = createOrderRecords({
    orderId: randomUUID(),
    userId,
    idempotencyKey,
    items,
  });
  const cartUpdatedAt = cartResult.Item.updatedAt;

  try {
    await db.send(new TransactWriteCommand({
      TransactItems: [
        {
          Put: {
            TableName: process.env.ORDERS_TABLE,
            Item: records.order,
            ConditionExpression: "attribute_not_exists(orderId)",
          },
        },
        {
          Put: {
            TableName: process.env.ORDERS_TABLE,
            Item: records.idempotency,
            ConditionExpression: "attribute_not_exists(orderId)",
          },
        },
        {
          Put: {
            TableName: process.env.OUTBOX_TABLE,
            Item: records.outbox,
            ConditionExpression: "attribute_not_exists(eventId)",
          },
        },
        {
          Update: {
            TableName: process.env.CARTS_TABLE,
            Key: { userId },
            UpdateExpression: "SET items = :emptyItems, updatedAt = :updatedAt",
            ConditionExpression: "updatedAt = :expectedUpdatedAt",
            ExpressionAttributeValues: {
              ":emptyItems": [],
              ":updatedAt": new Date().toISOString(),
              ":expectedUpdatedAt": cartUpdatedAt,
            },
          },
        },
      ],
    }));
    return response(201, { order: records.order, replayed: false });
  } catch (error) {
    if (error?.name === "TransactionCanceledException") {
      const racedOrder = await findExistingOrder(userId, idempotencyKey);
      if (racedOrder) return response(200, { order: racedOrder, replayed: true });
      return response(409, { error: "Order changed during checkout; retry with a new request" });
    }
    throw error;
  }
}

async function getOrder(event, userId) {
  const orderId = event?.pathParameters?.orderId;
  if (!orderId || orderId.startsWith("IDEMP#")) return response(404, { error: "Order not found" });
  const result = await db.send(new GetCommand({
    TableName: process.env.ORDERS_TABLE,
    Key: { orderId },
  }));
  if (!result.Item || result.Item.userId !== userId) return response(404, { error: "Order not found" });
  return response(200, { order: result.Item });
}

export async function handler(event) {
  try {
    const userId = authenticatedUserId(event);
    const method = event?.requestContext?.http?.method;
    if (method === "POST") return await createOrder(event, userId);
    if (method === "GET") return await getOrder(event, userId);
    return response(405, { error: "Method not allowed" });
  } catch (error) {
    console.error("orders request failed", { name: error?.name });
    return errorResponse(error);
  }
}
