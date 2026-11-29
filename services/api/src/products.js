import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, QueryCommand, ScanCommand } from "@aws-sdk/lib-dynamodb";
import { errorResponse, response } from "./http.js";

const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));

export async function handler(event) {
  try {
    const category = event?.queryStringParameters?.category;
    const result = category
      ? await db.send(new QueryCommand({
          TableName: process.env.PRODUCTS_TABLE,
          IndexName: "category-index",
          KeyConditionExpression: "category = :category",
          ExpressionAttributeValues: { ":category": category },
          Limit: 50,
        }))
      : await db.send(new ScanCommand({ TableName: process.env.PRODUCTS_TABLE, Limit: 50 }));
    return response(200, { products: result.Items ?? [] });
  } catch (error) {
    console.error("products request failed", { name: error?.name });
    return errorResponse(error);
  }
}
