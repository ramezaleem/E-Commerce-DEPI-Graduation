import { Component, OnInit } from '@angular/core';
import { ActivatedRoute } from '@angular/router';
import { IallProducts } from '../interfaces/interface-all-product';
import { AllProductsService } from '../services/all-products.service';
import { ApiService } from '../services/api.service';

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
  products : IallProducts[]=[];
  id!:number;
  name!:string;
  image!:string;
  discount!:string;
  price!:number;
  originalPrice!:string |null ;
  rating!:number;
  numberOfRatings!:number;
  category? : string;
  private slug = '';

  constructor(private route: ActivatedRoute,
    private productsServ:AllProductsService, private api: ApiService
  ) {
    this.products = this.productsServ.getproducts(this.category!)
    console.log(this.products);
    console.log(this.route);
  }
  ngOnInit(): void {
    this.route.params.subscribe((item : any)=>{
      this.slug = item['slug'] || item['id'];
      this.api.get<any>(`/products/${this.slug}`).subscribe({ next: product => {
        this.id = product.id; this.name = product.name; this.image = 'assets/images/hero.jpg';
        this.discount = ''; this.price = product.price; this.originalPrice = null;
        this.rating = 0; this.numberOfRatings = 0; this.category = product.categoryName;
      }, error: error => console.error('Could not load product details', error) });
    });
  }


}

