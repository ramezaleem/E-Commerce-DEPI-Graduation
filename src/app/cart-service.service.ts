import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { ApiService } from './services/api.service';
import { productImage } from './services/product-images';
import { AllProductsService } from './services/all-products.service';
import { readLocal, writeLocal } from './services/local-store';
import { environment } from '../environments/environment';
import { Router } from '@angular/router';
import Swal from 'sweetalert2';

interface ApiCartItem { cartItemId: string; productId: string; productName: string; productSlug: string; currentUnitPrice: number; quantity: number; estimatedLineTotal: number; }
interface ApiCart { items: ApiCartItem[]; estimatedSubtotal: number; }
@Injectable({ providedIn: 'root' })
export class CartService {
  private readonly cartItems = new BehaviorSubject<any[]>([]);
  readonly cartItems$ = this.cartItems.asObservable();
  private readonly pending = new Set<string>();
  constructor(private api: ApiService, private router: Router, private catalog: AllProductsService) {
    if (environment.demoMode) this.cartItems.next(readLocal<any[]>('demoCart', []));
    else if (localStorage.getItem('accessToken')) this.refresh();
  }
  private map(cart: ApiCart): any[] { return cart.items.map(i => ({ id: i.cartItemId, quantity: i.quantity, item: { id: i.productId, name: i.productName, slug: i.productSlug, price: i.currentUnitPrice, image: productImage({ name: i.productName, slug: i.productSlug }), category: '' } })); }
  // The loaded catalog is the freshest figure; the product object covers items missing from it (e.g. while a search is active).
  private stockOf(productId: unknown, product: any): number | undefined {
    const listed: any = this.catalog.allProducts.find((p: any) => p.id === productId);
    return listed?.stock ?? product?.stock;
  }
  private quantityInCart(productId: unknown): number {
    return this.cartItems.value.filter(x => x.item.id === productId).reduce((sum, x) => sum + x.quantity, 0);
  }
  // Every way of adding or raising a quantity goes through this check on the resulting total.
  private fitsStock(productId: unknown, product: any, total: number): boolean {
    const stock = this.stockOf(productId, product);
    // Unknown stock: the real API validates it; the demo has no server to do so.
    if (stock === undefined) {
      if (!environment.demoMode) return true;
      Swal.fire('Please try again', 'Stock is still loading for this product.', 'info');
      return false;
    }
    if (total <= stock) return true;
    const inCart = this.quantityInCart(productId);
    Swal.fire('Not enough stock', stock <= 0 ? 'This product is out of stock.' : `Only ${stock} available${inCart ? `, and you have ${inCart} in your cart` : ''}.`, 'warning');
    return false;
  }
  private saveDemo(rows: any[]): void { writeLocal('demoCart', rows); this.cartItems.next(rows); }
  private fail(message: string, error: unknown): void { console.error(message, error); Swal.fire('Cart', message, 'error'); }
  refresh(): void { if (environment.demoMode) return; this.api.get<ApiCart>('/cart').subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => console.error('Could not load cart', error) }); }
  getCartItems(): any[] { return this.cartItems.value; }
  addToCart(product: any, quantity = 1): void {
    if (!Number.isInteger(quantity) || quantity < 1) { Swal.fire('Invalid quantity', 'Quantity must be a whole number, 1 or more.', 'warning'); return; }
    if (!environment.demoMode && !localStorage.getItem('accessToken')) { Swal.fire('Sign in required', 'Please sign in to add products to your cart.', 'info'); this.router.navigate(['/auth/login']); return; }
    if (!this.fitsStock(product.id, product, this.quantityInCart(product.id) + quantity)) return;
    if (environment.demoMode) {
      const rows = this.cartItems.value;
      const exists = rows.some(x => x.item.id === product.id);
      this.saveDemo(exists
        ? rows.map(x => x.item.id === product.id ? { ...x, quantity: x.quantity + quantity, item: { ...x.item, ...product } } : x)
        : [...rows, { id: product.id, quantity, item: { ...product } }]);
      this.added(product);
      return;
    }
    if (this.pending.has(product.id)) return;
    this.pending.add(product.id);
    this.api.post<ApiCart>('/cart/items', { productId: product.id, quantity }).subscribe({
      next: cart => { this.pending.delete(product.id); this.cartItems.next(this.map(cart)); this.added(product); },
      error: error => { this.pending.delete(product.id); this.fail('Could not add this item to your cart.', error); }
    });
  }
  private added(product: any): void { Swal.fire({ toast: true, position: 'top-end', icon: 'success', title: `${product.name} added to cart`, timer: 1500, showConfirmButton: false }); }
  updateQuantity(productId: string, _category: string, quantity: number): boolean {
    const item = this.cartItems.value.find(x => x.item.id === productId);
    if (!item) return false;
    // Lowering is always allowed, so an already over-stock cart can be corrected step by step.
    if (quantity > item.quantity && !this.fitsStock(productId, item.item, quantity)) return false;
    if (environment.demoMode) { this.saveDemo(this.cartItems.value.map(x => x.item.id === productId ? { ...x, quantity } : x)); return true; }
    this.api.put<ApiCart>(`/cart/items/${item.id}`, { quantity }).subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => { this.fail('Could not update the quantity.', error); this.refresh(); } });
    return true;
  }
  removeItem(productId: string, _category: string): void {
    const item = this.cartItems.value.find(x => x.item.id === productId);
    if (!item) return;
    if (environment.demoMode) { this.saveDemo(this.cartItems.value.filter(x => x.item.id !== productId)); return; }
    this.api.delete<void>(`/cart/items/${item.id}`).subscribe({ next: () => this.refresh(), error: error => this.fail('Could not remove the item.', error) });
  }
  clearCart(): void { if (environment.demoMode) { this.saveDemo([]); return; } this.api.delete<void>('/cart').subscribe({ next: () => this.cartItems.next([]), error: error => this.fail('Could not clear the cart.', error) }); }
  getTotalPrice(): number { return this.cartItems.value.reduce((sum, row) => sum + row.item.price * row.quantity, 0); }
  getCartCount(): number { return this.cartItems.value.reduce((count, row) => count + row.quantity, 0); }
}
