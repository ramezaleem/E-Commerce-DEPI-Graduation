import { Component } from '@angular/core';
import { NgForm } from '@angular/forms';
import { Router } from '@angular/router';
import { AuthService } from '../../../../../services/auth.service';
import Swal from 'sweetalert2';

@Component({
  selector: 'app-sign-up',
  templateUrl: './sign-up.component.html',
  styleUrl: './sign-up.component.scss'
})
export class SignUpComponent {
  submitting = false;

  constructor(private router : Router, private auth: AuthService){}
  register(form:NgForm){
    console.log(form);
  }
  password:string ='';
  showPassword:boolean=false;
  togglePasswordVisibility(){
    this.showPassword = !this.showPassword
  }
  submit(form?: NgForm){
    const data = form?.value;
    if (!form || !data || this.submitting) return;
    if (form.invalid) { form.control.markAllAsTouched(); return; }
    this.submitting = true;
    this.auth.register(data.email, data.password, data.password).subscribe({
      next: () => { this.submitting = false; Swal.fire('Account created', 'Check your email to verify your account, then sign in.', 'success'); this.router.navigate(['/auth/login']); },
      error: err => { this.submitting = false; Swal.fire('Registration failed', err.error?.detail || err.error?.title || 'Please review the entered information.', 'error'); }
    });
  }
  // name:string = '';
  // email: string = '';
  // // password: string = '';
  // message: string = '';


  // onRegister(form:NgForm) {
  //   console.log(form);
  //   console.log(form.value.password);

  //   if (this.email && this.password && this.name) {
  //     // Save the email and password to localStorage
  //     localStorage.setItem('userName', this.name);
  //     localStorage.setItem('userEmail', this.email);
  //     localStorage.setItem('userPassword', this.password);
  //     this.message = 'Registration successful! You can now log in.';
  //   } else {
  //     this.message = 'Please fill out all fields.';
  //   }
  //   // this.router.navigate(['/auth/login']);
  // }

}
