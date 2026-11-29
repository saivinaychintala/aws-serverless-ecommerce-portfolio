export function response(statusCode, payload) {
  return {
    statusCode,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
    body: JSON.stringify(payload),
  };
}

export function authenticatedUserId(event) {
  const userId = event?.requestContext?.authorizer?.jwt?.claims?.sub;
  if (typeof userId !== "string" || userId.length === 0) {
    const error = new Error("Authentication is required");
    error.statusCode = 401;
    throw error;
  }
  return userId;
}

export function parseJsonBody(event) {
  try {
    return JSON.parse(event?.body ?? "{}");
  } catch {
    const error = new Error("Request body must be valid JSON");
    error.statusCode = 400;
    throw error;
  }
}

export function errorResponse(error) {
  const statusCode = Number.isInteger(error?.statusCode) ? error.statusCode : 500;
  const message = statusCode >= 500 ? "Request could not be completed" : error.message;
  return response(statusCode, { error: message });
}
