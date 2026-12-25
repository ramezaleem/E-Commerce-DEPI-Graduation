import { AfterViewInit, Component, ElementRef, ViewChild } from '@angular/core';
import { GuardServService } from '../../../../../services/guard-serv.service';
import { Router } from '@angular/router';
import { NgForm } from '@angular/forms';
import { AuthService } from '../../../../../services/auth.service';
import Swal from 'sweetalert2';
import { CartService } from '../../../../../cart-service.service';
import { WishlistService } from '../../../../../wishlist.service';
import { environment } from '../../../../../../environments/environment';

interface GoogleCredentialResponse { credential: string; }
interface GoogleIdentityServices {
  accounts: { id: {
    initialize(options: { client_id: string; callback: (response: GoogleCredentialResponse) => void; use_fedcm_for_button: boolean }): void;
    renderButton(element: HTMLElement, options: { theme: string; size: string; text: string; width: number }): void;
  } };
}
declare global { interface Window { google?: GoogleIdentityServices; } }
@Component({
  selector: 'app-login',
  templateUrl: './login.component.html',
  styleUrl: './login.component.scss'
})
export class LoginComponent implements AfterViewInit {
  submitting = false;
@ViewChild('googleButton') googleButton?: ElementRef<HTMLElement>;
googleLoginUnavailable = false;
constructor(private guardServ:GuardServService,
  private router :Router, private auth: AuthService, private cart: CartService, private wishlist: WishlistService
){}
ngAfterViewInit(): void {
  if (!environment.googleClientId) { this.googleLoginUnavailable = true; return; }
  this.loadGoogleIdentity().then(() => {
    window.google?.accounts.id.initialize({ client_id: environment.googleClientId, callback: response => this.completeGoogleLogin(response.credential), use_fedcm_for_button: true });
    if (this.googleButton) window.google?.accounts.id.renderButton(this.googleButton.nativeElement, { theme: 'outline', size: 'large', text: 'signin_with', width: 320 });
  }).catch(() => { this.googleLoginUnavailable = true; });
}
private loadGoogleIdentity(): Promise<void> {
  if (window.google?.accounts.id) return Promise.resolve();
  return new Promise((resolve, reject) => {
    const existing = document.querySelector<HTMLScriptElement>('script[data-google-identity]');
    if (existing) { existing.addEventListener('load', () => resolve(), { once: true }); existing.addEventListener('error', () => reject(), { once: true }); return; }
    const script = document.createElement('script'); script.src = 'https://accounts.google.com/gsi/client'; script.async = true; script.defer = true; script.dataset['googleIdentity'] = 'true';
    script.onload = () => resolve(); script.onerror = () => reject(); document.head.appendChild(script);
  });
}
private completeGoogleLogin(idToken: string): void {
  this.auth.loginWithGoogle(idToken).subscribe({
    next: () => { this.guardServ.isloggedin = true; this.cart.refresh(); this.wishlist.refresh(); this.router.navigate(['/home']); },
    error: err => Swal.fire('Google sign-in failed', err.error?.detail || err.error?.title || 'Please try again.', 'error')
  });
}
submit(form: NgForm){
  if (this.submitting) return;
  if (form.invalid) { form.control.markAllAsTouched(); return; }
  this.submitting = true;
  this.auth.login(form.value.email, form.value.password).subscribe({
    next: () => { this.submitting = false; this.guardServ.isloggedin = true; this.cart.refresh(); this.wishlist.refresh(); this.router.navigate(['/home']); },
    error: err => { this.submitting = false; Swal.fire('Login failed', err.error?.detail || err.error?.title || 'Check your email and password.', 'error'); }
  });
}
  password: string = '';
  showPassword: boolean = false;
  togglePasswordVisibility() {
    this.showPassword = !this.showPassword; // Toggle password visibility
  }

  // onLogin() {
  //   // Handle login logic here
  //   console.log('Logging in with password:', this.password);
  // }

// email: string = '';
//   password: string = '';
//   errorMessage: string = '';


//   onLogin() {
//     const storedEmail = localStorage.getItem('userEmail');
//     const storedPassword = localStorage.getItem('userPassword');

//     if (this.email === storedEmail && this.password === storedPassword) {
//       this.errorMessage = 'Login successful!';
//       // Proceed to the dashboard or next part of the app
//     } else {
//       this.errorMessage = 'Invalid email or password. Please register first or check your credentials.';
//     }
//   }
// }
}
