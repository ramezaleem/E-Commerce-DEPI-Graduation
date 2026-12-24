import { Component, HostListener } from '@angular/core';
import { ApiService } from '../../../../services/api.service';
import Swal from 'sweetalert2';

@Component({
  selector: 'app-contact',
  templateUrl: './contact.component.html',
  styleUrl: './contact.component.scss',
})
export class ContactComponent {
  contact = { name: '', email: '', subject: '', message: '' };
  constructor(private api: ApiService) {}
  submit(): void { this.api.post('/contact', this.contact).subscribe({ next: () => { Swal.fire('Sent', 'Your message was submitted.', 'success'); this.contact = { name: '', email: '', subject: '', message: '' }; }, error: e => Swal.fire('Could not send', e.status === 429 ? 'Please wait a moment and try again.' : 'Please try again later.', 'error') }); }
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
