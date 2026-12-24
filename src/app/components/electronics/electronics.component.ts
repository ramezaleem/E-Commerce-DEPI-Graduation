import { Component, HostListener, OnInit } from '@angular/core';
import { AllProductsService } from '../../services/all-products.service';

@Component({
  selector: 'app-electronics',
  templateUrl: './electronics.component.html',
  styleUrl: './electronics.component.scss',
})
export class ElectronicsComponent implements OnInit {
  constructor(private prdServ: AllProductsService) {}
  allProducts: any[] = [];
  ngOnInit(): void { this.prdServ.products$.subscribe(items => this.allProducts = items.filter(p => p.category?.toLowerCase().includes('electronic'))); this.prdServ.loadProducts(); }
  showButton = false;
  @HostListener('window:scroll', [])
  onWindowScroll() {
    // Show the button when scrolled down 300px
    this.showButton = window.pageYOffset > 300;
  }
  scrollToTop() {
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }
}
