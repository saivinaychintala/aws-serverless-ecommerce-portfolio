import { mkdir, rm } from "node:fs/promises";
import { build } from "esbuild";

const outdir = new URL("../dist/", import.meta.url).pathname;
await rm(outdir, { recursive: true, force: true });
await mkdir(outdir, { recursive: true });
await build({
  entryPoints: {
    products: "src/products.js",
    cart: "src/cart.js",
    orders: "src/orders.js",
    "outbox-relay": "src/outbox-relay.js",
    fulfillment: "src/fulfillment.js",
  },
  bundle: true,
  platform: "node",
  target: "node24",
  format: "esm",
  outExtension: { ".js": ".mjs" },
  outdir,
  sourcemap: true,
});
