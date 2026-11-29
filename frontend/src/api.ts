import { fetchAuthSession } from "aws-amplify/auth";
import { getLocalDemoUser, localDemoMode } from "./auth";
import { demoProducts } from "./demoProducts";

export type Product = {
  productId: string;
  name: string;
  category: string;
  description: string;
  priceCents: number;
  currency: string;
  image?: string;
};

export type CartItem = { productId: string; quantity: number };
export type Order = {
  orderId: string;
  status: string;
  paymentStatus: string;
  totalCents: number;
  fulfilledAt?: string;
};

type LocalOrder = Order & { userId: string };
type LocalState = {
  carts: Record<string, CartItem[]>;
  orders: Record<string, LocalOrder>;
};

const apiBase = (import.meta.env.VITE_API_BASE_URL as string | undefined)?.replace(/\/$/, "") || "/api";
const localStateKey = "fieldgoods:portfolio-demo:v1";

function readLocalState(): LocalState {
  try {
    const saved = JSON.parse(localStorage.getItem(localStateKey) || "{}") as Partial<LocalState>;
    return { carts: saved.carts ?? {}, orders: saved.orders ?? {} };
  } catch {
    return { carts: {}, orders: {} };
  }
}

function writeLocalState(state: LocalState) {
  localStorage.setItem(localStateKey, JSON.stringify(state));
}

function localUserId() {
  const userId = getLocalDemoUser();
  if (!userId) throw new Error("Enter a local demo email to continue");
  return userId;
}

async function request<T>(path: string, init: RequestInit = {}, authenticated = false): Promise<T> {
  const headers = new Headers(init.headers);
  headers.set("content-type", "application/json");
  if (authenticated) {
    const session = await fetchAuthSession();
    const token = session.tokens?.idToken?.toString();
    if (!token) throw new Error("Sign in to continue");
    headers.set("authorization", `Bearer ${token}`);
  }
  const response = await fetch(`${apiBase}${path}`, { ...init, headers });
  const result = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(result.error || `Request failed (${response.status})`);
  return result as T;
}

export const api = {
  products: (category?: string) => {
    if (localDemoMode) {
      const products = demoProducts.filter((product) => !category || product.category === category);
      return Promise.resolve({ products });
    }
    const query = category ? `?category=${encodeURIComponent(category)}` : "";
    return request<{ products: Product[] }>(`/products${query}`);
  },
  cart: () => {
    if (localDemoMode) {
      const state = readLocalState();
      return Promise.resolve({ cart: { items: state.carts[localUserId()] ?? [] } });
    }
    return request<{ cart: { items: CartItem[] } }>("/cart", {}, true);
  },
  saveCart: (items: CartItem[]) => {
    if (localDemoMode) {
      const state = readLocalState();
      state.carts[localUserId()] = items.map((item) => ({ ...item }));
      writeLocalState(state);
      return Promise.resolve({ cart: { items: state.carts[localUserId()] } });
    }
    return request<{ cart: { items: CartItem[] } }>("/cart", {
      method: "PUT",
      body: JSON.stringify({ items }),
    }, true);
  },
  placeOrder: () => {
    if (localDemoMode) {
      const userId = localUserId();
      const state = readLocalState();
      const cart = state.carts[userId] ?? [];
      if (cart.length === 0) return Promise.reject(new Error("Cart is empty"));
      const productById = new Map(demoProducts.map((product) => [product.productId, product]));
      const totalCents = cart.reduce((total, item) => total + (productById.get(item.productId)?.priceCents ?? 0) * item.quantity, 0);
      const order: LocalOrder = {
        orderId: crypto.randomUUID(),
        userId,
        status: "PENDING_FULFILLMENT",
        paymentStatus: "MOCK_APPROVED",
        totalCents,
      };
      state.orders[order.orderId] = order;
      state.carts[userId] = [];
      writeLocalState(state);
      globalThis.setTimeout(() => {
        const currentState = readLocalState();
        const currentOrder = currentState.orders[order.orderId];
        if (currentOrder?.status === "PENDING_FULFILLMENT") {
          currentState.orders[order.orderId] = {
            ...currentOrder,
            status: "FULFILLED",
            fulfilledAt: new Date().toISOString(),
          };
          writeLocalState(currentState);
        }
      }, 400);
      return Promise.resolve({ order, replayed: false });
    }
    return request<{ order: Order; replayed: boolean }>("/orders", {
      method: "POST",
      headers: { "Idempotency-Key": crypto.randomUUID() },
      body: "{}",
    }, true);
  },
  order: (orderId: string) => {
    if (localDemoMode) {
      const order = readLocalState().orders[orderId];
      if (!order || order.userId !== localUserId()) return Promise.reject(new Error("Order not found"));
      return Promise.resolve({ order });
    }
    return request<{ order: Order }>(`/orders/${encodeURIComponent(orderId)}`, {}, true);
  },
};
