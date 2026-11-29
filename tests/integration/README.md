# Live-stack smoke check

The application unit tests run locally. This guide is for a temporary AWS deployment; it requires a test Cognito user and should be followed before teardown.

1. Open the CloudFront URL from the Terraform output named cloudfront_url.
2. Use the deployed user pool to create an administrator-managed test user with `aws cognito-idp admin-create-user`. Cognito emails a temporary password; the storefront asks for a new password on first sign-in. Self-registration is disabled.
3. Sign in, browse products, add one item to the cart, and verify the bag count and estimated total.
4. Place a mock order. Confirm the order ID appears and the order status moves from PENDING_FULFILLMENT to FULFILLED after the event flow runs.
5. Repeat the checkout request with the same `Idempotency-Key` using an API client and confirm it returns the original order instead of creating a second one.
6. For event idempotency, copy the order ID from the storefront and read its Cognito user ID from DynamoDB:

   ```bash
   ORDER_ID="replace-with-order-id"
   ORDERS_TABLE="$(terraform -chdir=terraform/environments/dev output -raw orders_table_name)"
   USER_ID="$(aws dynamodb get-item --table-name "$ORDERS_TABLE" --key "{\"orderId\":{\"S\":\"$ORDER_ID\"}}" --query 'Item.userId.S' --output text --region "$AWS_REGION")"
   EVENT_BUS="$(terraform -chdir=terraform/environments/dev output -raw orders_event_bus_name)"
   cat > /tmp/order-placed-replay.json <<EOF
   [{"EventBusName":"$EVENT_BUS","Source":"portfolio.ecommerce.orders","DetailType":"OrderPlaced","Detail":"{\"orderId\":\"$ORDER_ID\",\"userId\":\"$USER_ID\",\"eventId\":\"replay-check-$ORDER_ID\"}"}]
   EOF
   aws events put-events --entries file:///tmp/order-placed-replay.json --region "$AWS_REGION"
   aws events put-events --entries file:///tmp/order-placed-replay.json --region "$AWS_REGION"
   ```

   Read the order before and after replay and confirm it remains `FULFILLED` with the same `fulfilledAt` value.
7. For the DLQ exercise, send a disposable invalid message to the fulfillment queue and verify it is moved to the fulfillment DLQ after three receives. The project stack teardown removes both queues.

   ```bash
   QUEUE_URL="$(terraform -chdir=terraform/environments/dev output -raw fulfillment_queue_url)"
   DLQ_URL="$(terraform -chdir=terraform/environments/dev output -raw fulfillment_dlq_url)"
   aws sqs send-message --queue-url "$QUEUE_URL" --message-body '{"detail":{}}' --region "$AWS_REGION"
   sleep 45
   aws sqs get-queue-attributes --queue-url "$DLQ_URL" --attribute-names ApproximateNumberOfMessages --region "$AWS_REGION"
   ```

   This live exercise may incur AWS charges. Skip it when the $0-cost limit is required.
8. Run the guarded destroy-dev script and verify the application stack and temporary state bucket are gone. The account-level budget alert remains.

Never use a real payment method or production customer data in this demo.
