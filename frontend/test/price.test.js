import test from "node:test";
import assert from "node:assert/strict";
import { formatPrice } from "../src/price.ts";

test("formats integer minor units as currency", () => {
  assert.equal(formatPrice(1299), "$12.99");
  assert.equal(formatPrice(0), "$0.00");
});
