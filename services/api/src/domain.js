export function validateCartItems(items, { allowEmpty = false } = {}) {
  if (!Array.isArray(items) || (!allowEmpty && items.length === 0) || items.length > 20) {
    throw new Error("Cart must contain between 1 and 20 distinct products");
  }

  const seen = new Set();
  return items.map((item) => {
    const productId = typeof item?.productId === "string" ? item.productId.trim() : "";
    const quantity = Number(item?.quantity);
    if (!productId || productId.length > 80 || seen.has(productId)) {
      throw new Error("Each cart item must have a unique productId");
    }
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > 10) {
      throw new Error("Quantity must be an integer from 1 to 10");
    }
    seen.add(productId);
    return { productId, quantity };
  });
}

export function priceCart(items, productsById) {
  return items.map(({ productId, quantity }) => {
    const product = productsById.get(productId);
    if (!product || !Number.isSafeInteger(product.priceCents) || product.priceCents < 0) {
      throw new Error(`Product is unavailable: ${productId}`);
    }
    return {
      productId,
      name: product.name,
      quantity,
      unitPriceCents: product.priceCents,
      lineTotalCents: product.priceCents * quantity,
    };
  });
}

export function createOrderRecords({ orderId, userId, idempotencyKey, items, now }) {
  if (!orderId || !userId || !idempotencyKey || !Array.isArray(items) || items.length === 0) {
    throw new Error("Order details are incomplete");
  }
  const totalCents = items.reduce((total, item) => total + item.lineTotalCents, 0);
  if (!Number.isSafeInteger(totalCents) || totalCents <= 0) {
    throw new Error("Order total is invalid");
  }
  const createdAt = now ?? new Date().toISOString();
  const eventId = `order-placed-${orderId}`;
  const order = {
    orderId,
    userId,
    items,
    totalCents,
    status: "PENDING_FULFILLMENT",
    paymentStatus: "MOCK_APPROVED",
    createdAt,
    idempotencyKey,
  };
  const idempotency = {
    orderId: `IDEMP#${userId}#${idempotencyKey}`,
    userId,
    targetOrderId: orderId,
    createdAt,
  };
  const outbox = {
    eventId,
    eventType: "OrderPlaced",
    detail: { orderId, userId, totalCents },
    status: "NEW",
    createdAt,
  };
  return { order, idempotency, outbox };
}

export function nextFulfillmentStatus(currentStatus) {
  if (currentStatus === "PENDING_FULFILLMENT" || currentStatus === "FULFILLED") {
    return "FULFILLED";
  }
  throw new Error(`Order cannot be fulfilled from status ${currentStatus ?? "unknown"}`);
}
