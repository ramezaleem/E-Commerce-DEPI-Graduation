import { Component, HostListener } from '@angular/core';
import { ApiService } from '../../../../services/api.service';
import Swal from 'sweetalert2';
import { NgForm } from '@angular/forms';

@Component({
  selector: 'app-contact',
  templateUrl: './contact.component.html',
  styleUrl: './contact.component.scss',
})
export class ContactComponent {
  contact = { name: '', email: '', subject: '', message: '' };
  constructor(private api: ApiService) {}
  sending = false;
  submit(form: NgForm): void {
    if (this.sending) return;
    if (form.invalid) { form.control.markAllAsTouched(); return; }
    this.sending = true;
    this.api.post('/contact', this.contact).subscribe({
      next: () => { this.sending = false; Swal.fire('Sent', 'Your message was submitted.', 'success'); form.resetForm({ name: '', email: '', subject: '', message: '' }); },
      error: e => { this.sending = false; Swal.fire('Could not send', e.status === 429 ? 'Please wait a moment and try again.' : 'Please try again later.', 'error'); }
    });
  }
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
