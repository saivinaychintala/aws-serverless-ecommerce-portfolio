import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, GetCommand, PutCommand } from "@aws-sdk/lib-dynamodb";
import { authenticatedUserId, errorResponse, parseJsonBody, response } from "./http.js";
import { validateCartItems } from "./domain.js";

const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const ttlSeconds = 7 * 24 * 60 * 60;

export async function handler(event) {
  try {
    const userId = authenticatedUserId(event);
    const method = event?.requestContext?.http?.method;
    if (method === "GET") {
      const result = await db.send(new GetCommand({
        TableName: process.env.CARTS_TABLE,
        Key: { userId },
      }));
      return response(200, { cart: result.Item ?? { userId, items: [] } });
    }
    if (method === "PUT") {
      const items = validateCartItems(parseJsonBody(event).items, { allowEmpty: true });
      const updatedAt = new Date().toISOString();
      await db.send(new PutCommand({
        TableName: process.env.CARTS_TABLE,
        Item: {
          userId,
          items,
          updatedAt,
          expiresAt: Math.floor(Date.now() / 1000) + ttlSeconds,
        },
      }));
      return response(200, { cart: { userId, items, updatedAt }, saved: true });
    }
    return response(405, { error: "Method not allowed" });
  } catch (error) {
    console.error("cart request failed", { name: error?.name });
    return errorResponse(error);
  }
}
