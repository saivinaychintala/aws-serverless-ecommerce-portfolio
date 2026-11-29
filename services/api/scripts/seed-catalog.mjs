import { readFile } from "node:fs/promises";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, BatchWriteCommand } from "@aws-sdk/lib-dynamodb";

const tableName = process.env.PRODUCTS_TABLE;
if (!tableName) throw new Error("Set PRODUCTS_TABLE to the dev products table name");

const products = JSON.parse(await readFile(new URL("../data/products.json", import.meta.url), "utf8"));
const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const requests = products.map((product) => ({ PutRequest: { Item: product } }));

for (let index = 0; index < requests.length; index += 25) {
  await db.send(new BatchWriteCommand({
    RequestItems: { [tableName]: requests.slice(index, index + 25) },
  }));
}
console.log(`Seeded ${products.length} sample products into ${tableName}`);
