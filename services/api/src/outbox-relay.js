import { EventBridgeClient, PutEventsCommand } from "@aws-sdk/client-eventbridge";
import { unmarshall } from "@aws-sdk/util-dynamodb";

const events = new EventBridgeClient({});

export async function handler(event) {
  const entries = (event?.Records ?? [])
    .filter((record) => record.eventName === "INSERT" && record.dynamodb?.NewImage)
    .map((record) => unmarshall(record.dynamodb.NewImage))
    .filter((item) => item.eventType === "OrderPlaced" && item.status === "NEW")
    .map((item) => ({
      EventBusName: process.env.EVENT_BUS_NAME,
      Source: "portfolio.ecommerce.orders",
      DetailType: item.eventType,
      Time: new Date(item.createdAt),
      Detail: JSON.stringify({ ...item.detail, eventId: item.eventId }),
    }));

  if (entries.length === 0) return { published: 0 };
  const result = await events.send(new PutEventsCommand({ Entries: entries }));
  if ((result.FailedEntryCount ?? 0) > 0) {
    console.error("EventBridge rejected outbox entries", { failedEntryCount: result.FailedEntryCount });
    throw new Error("One or more outbox events could not be published");
  }
  return { published: entries.length };
}
