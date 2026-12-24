import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { ApiService } from './services/api.service';

interface ApiCartItem { cartItemId: string; productId: string; productName: string; productSlug: string; currentUnitPrice: number; quantity: number; estimatedLineTotal: number; }
interface ApiCart { items: ApiCartItem[]; estimatedSubtotal: number; }
@Injectable({ providedIn: 'root' })
export class CartService {
  private readonly cartItems = new BehaviorSubject<any[]>([]);
  readonly cartItems$ = this.cartItems.asObservable();
  constructor(private api: ApiService) { if (localStorage.getItem('accessToken')) this.refresh(); }
  private map(cart: ApiCart): any[] { return cart.items.map(i => ({ id: i.cartItemId, quantity: i.quantity, item: { id: i.productId, name: i.productName, slug: i.productSlug, price: i.currentUnitPrice, image: 'assets/images/hero.jpg', category: '' } })); }
  refresh(): void { this.api.get<ApiCart>('/cart').subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => console.error('Could not load cart', error) }); }
  getCartItems(): any[] { return this.cartItems.value; }
  addToCart(product: any, quantity = 1): void { this.api.post<ApiCart>('/cart/items', { productId: product.id, quantity }).subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => console.error('Could not add cart item', error) }); }
  updateQuantity(productId: string, _category: string, quantity: number): void { const item = this.cartItems.value.find(x => x.item.id === productId); if (item) this.api.put<ApiCart>(`/cart/items/${item.id}`, { quantity }).subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => console.error('Could not update cart item', error) }); }
  removeItem(productId: string, _category: string): void { const item = this.cartItems.value.find(x => x.item.id === productId); if (item) this.api.delete<void>(`/cart/items/${item.id}`).subscribe({ next: () => this.refresh(), error: error => console.error('Could not remove cart item', error) }); }
  clearCart(): void { this.api.delete<void>('/cart').subscribe({ next: () => this.cartItems.next([]), error: error => console.error('Could not clear cart', error) }); }
  getTotalPrice(): number { return this.cartItems.value.reduce((sum, row) => sum + row.item.price * row.quantity, 0); }
  getCartCount(): number { return this.cartItems.value.reduce((count, row) => count + row.quantity, 0); }
}
