import { useEffect, useMemo, useState } from "react";
import { getCurrentUser, fetchAuthSession } from "aws-amplify/auth";
import { AuthPanel } from "./AuthPanel";
import { api, type CartItem, type Order, type Product } from "./api";
import { demoProducts } from "./demoProducts";
import { formatPrice } from "./price";
import { getLocalDemoUser, localDemoMode, setLocalDemoUser } from "./auth";

const categories = ["all", "home", "stationery", "accessories"];

export default function App() {
  const [products, setProducts] = useState<Product[]>([]);
  const [cart, setCart] = useState<CartItem[]>([]);
  const [category, setCategory] = useState("all");
  const [search, setSearch] = useState("");
  const [user, setUser] = useState<string | null>(null);
  const [notice, setNotice] = useState("");
  const [loading, setLoading] = useState(true);
  const [checkingOut, setCheckingOut] = useState(false);
  const [lastOrder, setLastOrder] = useState<Order | null>(null);

  useEffect(() => {
    setLoading(true);
    api.products(category === "all" ? undefined : category)
      .then((result) => setProducts(result.products))
      .catch((error: Error) => {
        if (import.meta.env.DEV) {
          setProducts(demoProducts.filter((product) => category === "all" || product.category === category));
          setNotice("Local preview data is active. Configure the API endpoint for checkout.");
        } else {
          setNotice(error.message);
        }
      })
      .finally(() => setLoading(false));
  }, [category]);

  useEffect(() => {
    if (localDemoMode) {
      setUser(getLocalDemoUser());
      return;
    }
    getCurrentUser().then(async (current) => {
      const session = await fetchAuthSession();
      setUser(current.signInDetails?.loginId || session.tokens?.idToken?.payload.email as string || "Demo customer");
    }).catch(() => setUser(null));
  }, []);

  useEffect(() => {
    if (!user) { setCart([]); return; }
    api.cart().then((result) => setCart(result.cart.items ?? [])).catch((error: Error) => setNotice(error.message));
  }, [user]);

  const visibleProducts = useMemo(() => products.filter((product) => {
    const term = search.trim().toLowerCase();
    return !term || `${product.name} ${product.description}`.toLowerCase().includes(term);
  }), [products, search]);

  const cartCount = cart.reduce((total, item) => total + item.quantity, 0);
  const cartTotal = cart.reduce((total, item) => {
    const product = products.find((candidate) => candidate.productId === item.productId);
    return total + (product?.priceCents ?? 0) * item.quantity;
  }, 0);

  async function addToCart(product: Product) {
    if (!user) { setNotice("Sign in to add items to your cart."); return; }
    const existing = cart.find((item) => item.productId === product.productId);
    const next = existing
      ? cart.map((item) => item.productId === product.productId ? { ...item, quantity: Math.min(item.quantity + 1, 10) } : item)
      : [...cart, { productId: product.productId, quantity: 1 }];
    try {
      const result = await api.saveCart(next);
      setCart(result.cart.items);
      setNotice(`${product.name} added to your cart.`);
    } catch (error) { setNotice(error instanceof Error ? error.message : "Cart could not be saved."); }
  }

  async function checkout() {
    setCheckingOut(true);
    setNotice("");
    try {
      const result = await api.placeOrder();
      setLastOrder(result.order);
      setNotice(result.replayed ? "Existing order returned safely." : "Mock order placed. Fulfillment is processing asynchronously.");
      setCart([]);
    } catch (error) { setNotice(error instanceof Error ? error.message : "Checkout could not be completed."); }
    finally { setCheckingOut(false); }
  }

  async function refreshOrder() {
    if (!lastOrder) return;
    try {
      const result = await api.order(lastOrder.orderId);
      setLastOrder(result.order);
      setNotice(`Order status: ${result.order.status.replaceAll("_", " ")}.`);
    } catch (error) { setNotice(error instanceof Error ? error.message : "Order status could not be loaded."); }
  }

  function onSignedIn(email: string) { setUser(email); setNotice(`Welcome, ${email}.`); }

  return (
    <div className="site-shell">
      <header className="topbar">
        <a className="brand" href="#top" aria-label="Fieldgoods home"><span className="brand-mark">F</span>fieldgoods</a>
        <nav aria-label="Main navigation"><a href="#shop">Shop</a><a href="#story">Our approach</a></nav>
        <a className="cart-link" href="#cart" aria-label={`Cart with ${cartCount} items`}>Bag <span>{cartCount}</span></a>
      </header>

      <main id="top">
        <section className="hero">
          <div className="hero-copy">
            <p className="eyebrow">Small goods for thoughtful days</p>
            <h1>Good things<br /><em>keep good company.</em></h1>
            <p className="hero-description">Everyday objects, picked for their usefulness, made to stay in rotation.</p>
            <a className="dark-button hero-button" href="#shop">Explore the collection <span aria-hidden="true">↗</span></a>
          </div>
          <div className="hero-art" role="img" aria-label="A calm work desk with everyday essentials">
            <div className="art-sun" /><div className="art-book"><span>NOTES<br />& IDEAS</span></div><div className="art-mug" /><div className="art-plant">✳</div><div className="art-caption">OBJECTS THAT MAKE THE EVERYDAY A LITTLE BETTER</div>
          </div>
          <div className="hero-index">01 / 04</div>
        </section>

        <section className="trust-strip" aria-label="Store highlights">
          <span>Thoughtful essentials</span><span>Made for daily use</span><span>Free shipping over $50</span><span>Easy 30-day returns</span>
        </section>

        <section className="shop-section" id="shop">
          <div className="section-heading">
            <div><p className="eyebrow">The collection</p><h2>Useful by nature.</h2></div>
            <p>A few well-chosen things<br />for the rhythms of everyday life.</p>
          </div>
          <div className="shop-controls">
            <div className="category-tabs" role="tablist" aria-label="Filter by category">
              {categories.map((item) => <button key={item} className={category === item ? "active" : ""} onClick={() => setCategory(item)} role="tab" aria-selected={category === item}>{item}</button>)}
            </div>
            <label className="search-label"><span aria-hidden="true">⌕</span><input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Find something" aria-label="Search products" /></label>
          </div>
          {loading ? <p className="state-message">Gathering the collection…</p> : visibleProducts.length === 0 ? <p className="state-message">No products match that search.</p> : (
            <div className="product-grid">
              {visibleProducts.map((product, index) => <article className="product-card" key={product.productId}>
                <div className={`product-image product-art-${index % 4}`}>
                  {product.image && <img src={product.image} alt="" loading="lazy" />}
                  <span className="product-category">{product.category}</span>
                  <button className="add-button" aria-label={`Add ${product.name} to bag`} onClick={() => addToCart(product)}>+</button>
                </div>
                <div className="product-meta"><div><h3>{product.name}</h3><p>{product.description}</p></div><strong>{formatPrice(product.priceCents, product.currency)}</strong></div>
              </article>)}
            </div>
          )}
        </section>

        <section className="story-section" id="story">
          <div className="story-art"><div className="story-shape">FG</div><p>LESS, BUT<br />BETTER.</p></div>
          <div className="story-copy"><p className="eyebrow">Our approach</p><h2>Keep what<br /><em>works beautifully.</em></h2><p>We believe the best everyday objects earn their place. A considered collection, honest materials, and the kind of usefulness that becomes part of your routine.</p><a href="#shop">Find your everyday favorite <span>↗</span></a></div>
        </section>

        <section className="checkout-section" id="cart">
          <div className="checkout-copy"><p className="eyebrow">Your bag · {cartCount} items</p><h2>A good choice<br />is on its way.</h2><p>Sign in to save your bag and place a demo order. Checkout uses a mock payment result and never charges a card.</p></div>
          <div className="checkout-panel">
            <AuthPanel user={user} onSignedIn={onSignedIn} onSignedOut={() => { setLocalDemoUser(null); setUser(null); setLastOrder(null); }} />
            {user && <div className="cart-summary">
              <div className="summary-row"><span>Items</span><span>{cartCount}</span></div>
              <div className="summary-row total-row"><span>Estimated total</span><strong>{formatPrice(cartTotal)}</strong></div>
              <button className="dark-button checkout-button" onClick={checkout} disabled={checkingOut || cartCount === 0}>{checkingOut ? "Placing order…" : "Place mock order"}<span>→</span></button>
              {lastOrder && <div className="order-status"><span>Latest order</span><strong>{lastOrder.orderId.slice(0, 8)}</strong><span>{lastOrder.status.replaceAll("_", " ")}</span><button className="text-button" onClick={refreshOrder}>Refresh</button></div>}
            </div>}
            {notice && <p className="notice" role="status">{notice}</p>}
          </div>
        </section>
      </main>

      <footer className="footer"><a className="brand" href="#top"><span className="brand-mark">F</span>fieldgoods</a><p>Made for everyday, built for the long run.</p><span>© 2026 Fieldgoods · Portfolio demo</span></footer>
      <div className="demo-badge">PORTFOLIO DEMO · MOCK CHECKOUT</div>
    </div>
  );
}
