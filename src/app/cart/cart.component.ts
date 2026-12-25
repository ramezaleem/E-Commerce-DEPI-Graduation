import { Component, OnInit, OnDestroy } from '@angular/core';
import { CartService } from '../cart-service.service';
import { Subscription } from 'rxjs';
import { ApiService } from '../services/api.service';
import { ProfileService } from '../services/profile.service';
import { OrderService } from '../services/order.service';
import Swal from 'sweetalert2';
import { Router } from '@angular/router';
import { environment } from '../../environments/environment';

@Component({
  selector: 'app-cart',
  templateUrl: './cart.component.html',
  styleUrl: './cart.component.scss'
})
export class CartComponent implements OnInit, OnDestroy {
  cartproducts: any[] = [];
  totalPrice: number = 0;
  submitting = false;
  private cartSubscription: Subscription | undefined;

  constructor(private cartService: CartService, private api: ApiService, private profile: ProfileService, private orders: OrderService, private router: Router) {}

  ngOnInit(): void {
    this.cartSubscription = this.cartService.cartItems$.subscribe(items => {
      this.cartproducts = items;
      this.calculateTotal();
    });
  }

  calculateTotal() {
    this.totalPrice = this.cartService.getTotalPrice();
  }

  detectChange(product: any, input: HTMLInputElement) {
    let quantity = Number(input.value);
    if (!Number.isInteger(quantity) || quantity < 1) {
      quantity = 1;
      Swal.fire('Invalid quantity', 'Quantity must be a whole number, 1 or more.', 'warning');
    }
    const accepted = this.cartService.updateQuantity(product.item.id, product.item.category, quantity);
    input.value = String(accepted ? quantity : product.quantity);
    this.calculateTotal();
  }

  delete(index: number) {
    const product = this.cartproducts[index];
    this.cartService.removeItem(product.item.id, product.item.category);
  }

  checkout(): void {
    if (this.submitting || !this.cartproducts.length) return;
    if (environment.demoMode) {
      this.cartService.clearCart();
      Swal.fire('طلب تجريبي', 'دي نسخة عرض: مفيش طلب اتبعت ولا أي دفع حصل.', 'success');
      return;
    }
    const address = this.profile.getProfile().addresses?.[0];
    if (!address) { Swal.fire('Shipping address required', 'Add a shipping address in your account before checkout.', 'info'); this.router.navigate(['/account'], { queryParams: { tab: 'addresses' } }); return; }
    this.submitting = true;
    this.api.post('/checkout/orders', { shippingAddressId: address.id, savedPaymentMethodId: null, couponCode: null }).subscribe({
      next: () => { this.submitting = false; this.cartService.refresh(); this.orders.refresh(); Swal.fire('Order placed', 'Your order was submitted successfully.', 'success'); this.router.navigate(['/account'], { queryParams: { tab: 'orders' } }); },
      error: e => { this.submitting = false; Swal.fire('Checkout failed', e.error?.detail || e.error?.title || 'Please check your cart and shipping address.', 'error'); }
    });
  }

  ngOnDestroy(): void {
    if (this.cartSubscription) {
      this.cartSubscription.unsubscribe();
    }
  }
}
