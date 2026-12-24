import { Component } from '@angular/core';
import { GuardServService } from '../../../../../services/guard-serv.service';
import { Router } from '@angular/router';
import { NgForm } from '@angular/forms';
import { AuthService } from '../../../../../services/auth.service';
import Swal from 'sweetalert2';
import { CartService } from '../../../../../cart-service.service';
import { WishlistService } from '../../../../../wishlist.service';
@Component({
  selector: 'app-login',
  templateUrl: './login.component.html',
  styleUrl: './login.component.scss'
})
export class LoginComponent {
constructor(private guardServ:GuardServService,
  private router :Router, private auth: AuthService, private cart: CartService, private wishlist: WishlistService
){}
submit(form: NgForm){
  if (form.invalid) return;
  this.auth.login(form.value.email, form.value.password).subscribe({
    next: () => { this.guardServ.isloggedin = true; this.cart.refresh(); this.wishlist.refresh(); this.router.navigate(['/home']); },
    error: err => Swal.fire('Login failed', err.error?.detail || err.error?.title || 'Check your email and password.', 'error')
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
