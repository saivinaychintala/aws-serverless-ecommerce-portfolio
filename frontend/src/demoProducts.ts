import type { Product } from "./api";

export const demoProducts: Product[] = [
  { productId: "mug-01", name: "Cloud Brew Mug", category: "home", description: "Ceramic mug for your next deploy", priceCents: 1299, currency: "USD" },
  { productId: "notebook-01", name: "Build Notes Notebook", category: "stationery", description: "A dotted notebook for architecture sketches", priceCents: 899, currency: "USD" },
  { productId: "tote-01", name: "Ship It Tote", category: "accessories", description: "Reusable canvas tote for daily errands", priceCents: 1799, currency: "USD" },
  { productId: "bottle-01", name: "Focus Bottle", category: "accessories", description: "Insulated bottle for focused work sessions", priceCents: 2199, currency: "USD" },
  { productId: "desk-01", name: "Minimal Desk Mat", category: "home", description: "A clean surface for your everyday setup", priceCents: 2499, currency: "USD" },
  { productId: "pen-01", name: "Precision Pen Set", category: "stationery", description: "A two-pen set for thoughtful notes", priceCents: 699, currency: "USD" },
];
