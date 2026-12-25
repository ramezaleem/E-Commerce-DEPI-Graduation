import { Injectable } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Observable, tap } from 'rxjs';
import { API_BASE_URL } from './api.service';

export interface AuthTokens { accessToken: string; refreshToken: string; userId: string; email: string; }
@Injectable({ providedIn: 'root' })
export class AuthService {
  constructor(private http: HttpClient) {}
  login(email: string, password: string): Observable<AuthTokens> { return this.http.post<AuthTokens>(`${API_BASE_URL}/auth/login`, { email, password }).pipe(tap(tokens => this.store(tokens))); }
  loginWithGoogle(idToken: string): Observable<AuthTokens> { return this.http.post<AuthTokens>(`${API_BASE_URL}/auth/google`, { idToken }).pipe(tap(tokens => this.store(tokens))); }
  register(email: string, password: string, confirmPassword: string): Observable<unknown> { return this.http.post(`${API_BASE_URL}/auth/register`, { email, password, confirmPassword }); }
  private store(tokens: AuthTokens): void { localStorage.setItem('accessToken', tokens.accessToken); localStorage.setItem('refreshToken', tokens.refreshToken); localStorage.setItem('isloggedin', 'true'); }
  isLoggedIn(): boolean { return !!localStorage.getItem('accessToken'); }
  logout(): void {
    const refreshToken = localStorage.getItem('refreshToken');
    this.clear();
    if (refreshToken) {
      this.http.post<void>(`${API_BASE_URL}/auth/logout`, { refreshToken }).subscribe({
        error: error => console.error('Could not revoke the refresh token on the API.', error)
      });
    }
  }
  private clear(): void { ['accessToken', 'refreshToken', 'isloggedin'].forEach(key => localStorage.removeItem(key)); }
}
