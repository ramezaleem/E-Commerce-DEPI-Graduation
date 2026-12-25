import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { ApiService } from './services/api.service';
import { productImage } from './services/product-images';
import { readLocal, writeLocal } from './services/local-store';
import { environment } from '../environments/environment';
import { Router } from '@angular/router';
import Swal from 'sweetalert2';
interface ApiWish { productId: string; name: string; slug: string; price: number; }
@Injectable({ providedIn: 'root' })
export class WishlistService {
  private readonly subject = new BehaviorSubject<any[]>([]);
  readonly wishlistItems$ = this.subject.asObservable();
  constructor(private api: ApiService, private router: Router) {
    if (environment.demoMode) this.subject.next(readLocal<any[]>('demoWishlist', []));
    else if (localStorage.getItem('accessToken')) this.refresh();
  }
  refresh(): void { if (environment.demoMode) return; this.api.get<ApiWish[]>('/wishlist').subscribe({ next: items => this.subject.next(items.map(i => ({ id: i.productId, slug: i.slug, name: i.name, price: i.price, category: '', image: productImage(i) }))), error: error => console.error('Could not load wishlist', error) }); }
  getWishlistItems(): any[] { return this.subject.value; }
  toggleWishlist(product: any): void {
    const exists = this.isInWishlist(product.id, product.category);
    if (environment.demoMode) {
      const items = exists ? this.subject.value.filter(x => x.id !== product.id) : [...this.subject.value, { ...product }];
      writeLocal('demoWishlist', items); this.subject.next(items); return;
    }
    if (!localStorage.getItem('accessToken')) { Swal.fire('Sign in required', 'Please sign in to use your wishlist.', 'info'); this.router.navigate(['/auth/login']); return; }
    const request = exists ? this.api.delete<void>(`/wishlist/items/${product.id}`) : this.api.post<void>(`/wishlist/items/${product.id}`, {});
    request.subscribe({ next: () => this.refresh(), error: error => { console.error('Could not update wishlist', error); Swal.fire('Wishlist', 'Could not update your wishlist.', 'error'); } });
  }
  isInWishlist(id: string | number, _category: string): boolean { return this.subject.value.some(item => item.id === id); }
  getWishlistCount(): number { return this.subject.value.length; }
}
