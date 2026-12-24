import { HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { catchError, switchMap, throwError } from 'rxjs';
import { API_BASE_URL } from './api.service';
export const authInterceptor: HttpInterceptorFn = (req, next) => {
  const http = inject(HttpClient);
  const token = localStorage.getItem('accessToken');
  const authenticated = token && req.url.startsWith(API_BASE_URL) && !req.url.includes('/auth/');
  const outgoing = authenticated ? req.clone({ setHeaders: { Authorization: `Bearer ${token}` } }) : req;
  return next(outgoing).pipe(catchError(error => {
    const refreshToken = localStorage.getItem('refreshToken');
    if (error.status !== 401 || !authenticated || !refreshToken || req.url.includes('/auth/refresh')) return throwError(() => error);
    return http.post<{ accessToken: string; refreshToken: string }>(`${API_BASE_URL}/auth/refresh`, { refreshToken }).pipe(
      switchMap(tokens => { localStorage.setItem('accessToken', tokens.accessToken); localStorage.setItem('refreshToken', tokens.refreshToken); return next(req.clone({ setHeaders: { Authorization: `Bearer ${tokens.accessToken}` } })); }),
      catchError(refreshError => { ['accessToken', 'refreshToken', 'isloggedin'].forEach(key => localStorage.removeItem(key)); return throwError(() => refreshError); })
    );
  }));
};
