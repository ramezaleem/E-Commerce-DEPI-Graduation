import {
  Component,
  OnInit,
  Input,
} from '@angular/core';
import { Router } from '@angular/router';
import { WishlistService } from '../../../wishlist.service';
import { CartService } from '../../../cart-service.service';

@Component({
  selector: 'app-product-card',
  templateUrl: './product-card.component.html',
  styleUrls: ['./product-card.component.scss'],
})
export class ProductCardComponent implements OnInit {
  constructor(private router: Router, private wishlistService: WishlistService, private cartService: CartService) {}
  
  @Input() product: any;
  @Input() showOverlay: boolean = false;
  
  quantity: number = 1;
  showBtn: boolean = false;

  getStars(rating: number): (boolean | null)[] {
    return Array.from({ length: 5 }, (_, index) => {
      if (rating >= index + 1) return true;
      if (rating >= index + 0.5) return null;
      return false;
    });
  }

  add() {
    this.cartService.addToCart(this.product, this.quantity);
    this.quantity = 1;
  }

  ngOnInit(): void {}

  toggleWishlist() {
    this.wishlistService.toggleWishlist(this.product);
  }

  isInWishlist(): boolean {
    return this.wishlistService.isInWishlist(this.product.id, this.product.category);
  }

  route() {
    this.router.navigate(['/product', this.product.slug || this.product.id]);
  }
}
