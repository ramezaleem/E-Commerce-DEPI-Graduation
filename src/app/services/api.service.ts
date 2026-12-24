import { Injectable } from '@angular/core';
import { HttpClient, HttpHeaders } from '@angular/common/http';
import { Observable } from 'rxjs';
import { environment } from '../../environments/environment';

export const API_BASE_URL = environment.apiBaseUrl;

@Injectable({ providedIn: 'root' })
export class ApiService {
  constructor(private http: HttpClient) {}
  get<T>(path: string, params?: Record<string, string | number | boolean>): Observable<T> { return this.http.get<T>(`${API_BASE_URL}${path}`, { params }); }
  post<T>(path: string, body: unknown): Observable<T> { return this.http.post<T>(`${API_BASE_URL}${path}`, body); }
  put<T>(path: string, body: unknown): Observable<T> { return this.http.put<T>(`${API_BASE_URL}${path}`, body); }
  delete<T>(path: string): Observable<T> { return this.http.delete<T>(`${API_BASE_URL}${path}`); }
  authHeaders(): HttpHeaders { const token = localStorage.getItem('accessToken'); return token ? new HttpHeaders({ Authorization: `Bearer ${token}` }) : new HttpHeaders(); }
}
