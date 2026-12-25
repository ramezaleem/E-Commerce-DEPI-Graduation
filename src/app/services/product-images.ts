// The products API does not always return an image, so it is resolved per product here.
const PHOTOS: Record<string, string> = {
  // Names from src/data/products.ts and Database/ECommerce_Database.sql
  'HAVIT HV-G92 Gamepad': 'PlayStation.png',
  'Ak-900 Wired Keyboard': 'Wired-Keyboard.jpeg',
  'IPS LCD Gaming Monitor': 'Gaming-Monitor.jpg',
  'Logitech Gaming Headset': 'Headset-Gaming.jpeg',
  'Razer BlackWidow Keyboard': 'Razer-Keyboard.jpeg',
  'ASUS 27" Gaming Monitor': 'ASUS-Gaming-Monitor.jpeg',
  'Canon Camera': 'ex2.png',
  'ASUS Gaming Laptop': 'ex3.png',
  'Shooter USB Gamepad': 'ex7.png',
  'RGB Liquid CPU Cooler': 'RGB-Liquid-CPU-Cooler.jpeg',
  'MEN Yarn Fleece Full-Zip Jacket': 'mens1.jpg',
  'Mens Winter Leather Jacket': 'mens2.jpg',
  'Mens Winter Leathers Jackets': 'mens2.jpg',
  "Men's Leather Formal Shoes": 'mens4.jpg',
  "Men's Leather Formal Wear shoes": 'mens4.jpg',
  "Casual Men's Brown Shoes": 'mens5.jpg',
  'Trekking & Running Shoes - black': 'mens7.jpg',
  'Pure Garment Dyed Cotton Shirt': 'mens8.jpg',
  "Men's Hoodies T-Shirt": 'mens9.jpg',
  'Relaxed Shirt': 'womens1.jpg',
  'Girls Pink Embroidered Design': 'womens2.jpg',
  'Girls pnk Embro design': 'womens2.jpg',
  'Black Floral Wrap Midi Skirt': 'womens3.jpg',
  'Womens Party Wear Shoes': 'womens4.jpg',
  'Girls T-Shirt': 'womens5.jpg',
  'Quilted Satin Jacket': 'ex6 (2).png',
  'The North Coot': 'north-coot.jpeg',
  'Gucci Duffle Bag': 'Gucci-bag.jpeg',
  'Small BookShelf': 'BookShelf.jpeg',
  'Small BookSelf': 'BookShelf.jpeg',
  'S-Series Comfort Chair': 'Chair.jpeg',
  'Kids Electric Car': 'ex5.png',
  'Product Set': 'ex4.png',
  'Zoom Soccer Cleats': 'ex6.png',
  'Dry Dog Food': 'ex1.png',
};

// Illustrations for the hosted demo catalog (assets/images/products/<slug>.svg).
const ILLUSTRATED = new Set([
  'active-smart-watch', 'adjustable-laptop-stand', 'ceramic-pour-over-set', 'classic-cotton-t-shirt',
  'classic-white-sneakers', 'cotton-throw-blanket', 'daily-moisturizing-cream', 'everyday-shoulder-bag',
  'everyday-wireless-earbuds', 'everyday-zip-hoodie', 'floral-day-dress', 'hydrating-face-serum',
  'lightweight-running-shoes', 'mineral-sunscreen-spf-50', 'portable-bluetooth-speaker',
  'ribbed-knit-cardigan', 'stackable-storage-baskets', 'straight-fit-denim-jeans', 'usb-c-fast-charger',
  'warm-glow-table-lamp',
]);

const normalize = (name: string) => name.toLowerCase().replace(/[^a-z0-9]/g, '');
const PHOTOS_BY_NAME = new Map(Object.entries(PHOTOS).map(([name, file]) => [normalize(name), file]));

export function productImage(product: { name: string; slug?: string; mainImageUrl?: string }): string {
  if (product.mainImageUrl) return product.mainImageUrl;
  const photo = PHOTOS_BY_NAME.get(normalize(product.name));
  if (photo) return `assets/images/${photo}`;
  const file = product.slug && ILLUSTRATED.has(product.slug) ? product.slug : 'placeholder';
  return `assets/images/products/${file}.svg`;
}
