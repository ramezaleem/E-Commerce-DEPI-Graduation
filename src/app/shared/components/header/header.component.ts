import { Component, HostListener, OnInit } from '@angular/core';
import { NavigationEnd, Router } from '@angular/router';
import { CartService } from '../../../cart-service.service';
import { WishlistService } from '../../../wishlist.service';
import { AuthService } from '../../../services/auth.service';
import { environment } from '../../../../environments/environment';

@Component({
  selector: 'app-header',
  templateUrl: './header.component.html',
  styleUrl: './header.component.scss',
})
export class HeaderComponent implements OnInit {
  get isAuthPage(): boolean {
    return this.router.url.startsWith('/auth');
  }

  get authActionText(): string {
    return this.router.url.startsWith('/auth/login') ? 'Create account' : 'Sign in';
  }

  get authActionRoute(): string {
    return this.router.url.startsWith('/auth/login') ? '/auth/SignUp' : '/auth/login';
  }

  get isLoggedIn(): boolean {
    return this.auth.isLoggedIn();
  }

  showBadge: boolean = false;
  productAmountCount: number = 0;
  wishlistCount: number = 0;
  showWishlistBadge: boolean = false;
  isSticky: boolean = false;
  readonly demoMode = environment.demoMode;

  searchQuery: string = '';

  constructor(
    private router: Router,
    private cartService: CartService,
    private wishlistService: WishlistService,
    private auth: AuthService
  ) {}

  ngOnInit(): void {
    // close the mobile menu once a link inside it has navigated
    this.router.events.subscribe((event) => {
      if (event instanceof NavigationEnd) {
        document.querySelector<HTMLElement>('#offcanvasWithBothOptions.show .btn-close')?.click();
      }
    });

    this.cartService.cartItems$.subscribe((items) => {
      this.productAmountCount = items.reduce((count, item) => count + item.quantity, 0);
      this.showBadge = this.productAmountCount > 0;
    });

    this.wishlistService.wishlistItems$.subscribe((items) => {
      this.wishlistCount = items.length;
      this.showWishlistBadge = this.wishlistCount > 0;
    });
  }

  onSearch() {
    if (this.searchQuery.trim()) {
      this.router.navigate(['/allProducts'], { queryParams: { q: this.searchQuery } });
    }
  }

  @HostListener('window:scroll', [])
  onWindowScroll() {
    const scroll = window.scrollY || window.pageYOffset;
    this.isSticky = scroll > 615;
  }

  logout() {
    this.auth.logout();
    this.router.navigate(['/auth/login']);
  }
}
