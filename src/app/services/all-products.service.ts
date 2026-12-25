import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { IallProducts } from '../interfaces/interface-all-product';
import { ApiService } from './api.service';
import { productImage } from './product-images';

interface ApiProduct { id: string; name: string; slug: string; description?: string; price: number; stockQuantity: number; categoryName: string; mainImageUrl?: string; }
interface ProductPage { items: ApiProduct[]; }
@Injectable({ providedIn: 'root' })
export class AllProductsService {
  private readonly subject = new BehaviorSubject<IallProducts[]>([]);
  private readonly categoryLists = new Map<string, IallProducts[]>();
  readonly products$ = this.subject.asObservable();
  get allProducts(): IallProducts[] { return this.subject.value; }
  constructor(private api: ApiService) { this.loadProducts(); }
  loadProducts(search = ''): void {
    this.api.get<ProductPage>('/products', { page: 1, pageSize: 100, sortBy: 'name', ...(search ? { search } : {}) }).subscribe({
      next: page => {
        const products = page.items.map(p => ({ id: p.id as unknown as number, slug: p.slug, description: p.description, name: p.name, image: productImage(p), discount: '', price: p.price, originalPrice: null, rating: 0, numberOfRatings: 0, category: p.categoryName } as IallProducts & { slug: string; description?: string }));
        this.subject.value.splice(0, this.subject.value.length, ...products);
        this.subject.next(this.subject.value);
        this.categoryLists.forEach((list, key) => list.splice(0, list.length, ...this.filter(products, key)));
      },
      error: error => console.error('Could not load products from the API', error)
    });
  }
  getproducts(category: string): IallProducts[] {
    if (category.toLowerCase() === 'all') return this.allProducts;
    const key = category.toLowerCase();
    if (!this.categoryLists.has(key)) this.categoryLists.set(key, this.filter(this.allProducts, key));
    return this.categoryLists.get(key)!;
  }
  private filter(products: IallProducts[], key: string): IallProducts[] {
    const aliases: Record<string, string[]> = { 'electronics': ['electronic'], 'men’s fashion': ['men', 'fashion'], 'woman’s fashion': ['women', 'woman', 'fashion'], 'baby’s & toys': ['baby', 'toy'], 'sports & outdoor': ['sport', 'outdoor'], 'groceries & pets': ['grocer', 'pet'], 'home & lifestyle': ['home', 'life'], 'health & beauty': ['health', 'beauty'], 'medicine': ['medic'] };
    const terms = aliases[key] || [key];
    return products.filter(p => terms.some(term => p.category?.toLowerCase().includes(term)));
  }
}
