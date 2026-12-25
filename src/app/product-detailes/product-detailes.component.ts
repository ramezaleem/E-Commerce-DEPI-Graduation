import { Component, OnInit } from '@angular/core';
import { ActivatedRoute } from '@angular/router';
import { ApiService } from '../services/api.service';
import { productImage } from '../services/product-images';
import { CartService } from '../cart-service.service';

@Component({
  selector: 'app-product-detailes',
  templateUrl: './product-detailes.component.html',
  styleUrl: './product-detailes.component.scss'
})
export class ProductDetailesComponent implements OnInit{
  // productId: string | null = null;

  getStars(rating: number): (boolean | null)[] {
    return Array.from({ length: 5 }, (_, index) => {
      if (rating >= index + 1) return true;
      if (rating >= index + 0.5) return null;
      return false;
    });
  }
  id!:number;
  name!:string;
  image!:string;
  discount!:string;
  price!:number;
  originalPrice!:string |null ;
  rating!:number;
  numberOfRatings!:number;
  category? : string;
  description = '';
  stock = 0;
  quantity = 1;
  private slug = '';
  private product: any;

  constructor(private route: ActivatedRoute,
    private api: ApiService, private cart: CartService
  ) {}
  ngOnInit(): void {
    this.route.params.subscribe((item : any)=>{
      this.slug = item['slug'] || item['id'];
      this.api.get<any>(`/products/${this.slug}`).subscribe({ next: product => {
        this.id = product.id; this.name = product.name; this.image = productImage(product);
        this.discount = ''; this.price = product.price; this.originalPrice = null;
        this.rating = 0; this.numberOfRatings = 0; this.category = product.categoryName;
        this.description = product.description ?? ''; this.stock = product.stockQuantity ?? 0; this.quantity = 1;
        this.product = { id: product.id, slug: product.slug, name: product.name, price: product.price, image: this.image, category: product.categoryName, stock: product.stockQuantity };
      }, error: error => console.error('Could not load product details', error) });
    });
  }

  addToCart(): void {
    if (!this.product) return;
    this.cart.addToCart(this.product, this.quantity);
  }
}

