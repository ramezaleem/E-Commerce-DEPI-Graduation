import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { ApiService } from './services/api.service';
interface ApiWish { productId: string; name: string; slug: string; price: number; }
@Injectable({ providedIn: 'root' })
export class WishlistService {
  private readonly subject = new BehaviorSubject<any[]>([]);
  readonly wishlistItems$ = this.subject.asObservable();
  constructor(private api: ApiService) { if (localStorage.getItem('accessToken')) this.refresh(); }
  refresh(): void { this.api.get<ApiWish[]>('/wishlist').subscribe({ next: items => this.subject.next(items.map(i => ({ id: i.productId, slug: i.slug, name: i.name, price: i.price, category: '', image: 'assets/images/hero.jpg' }))), error: error => console.error('Could not load wishlist', error) }); }
  getWishlistItems(): any[] { return this.subject.value; }
  toggleWishlist(product: any): void { const exists = this.isInWishlist(product.id, product.category); const request = exists ? this.api.delete<void>(`/wishlist/items/${product.id}`) : this.api.post<void>(`/wishlist/items/${product.id}`, {}); request.subscribe({ next: () => this.refresh(), error: error => console.error('Could not update wishlist', error) }); }
  isInWishlist(id: string | number, _category: string): boolean { return this.subject.value.some(item => item.id === id); }
  getWishlistCount(): number { return this.subject.value.length; }
}
