import React, { useState } from 'react';
import {
  signInWithEmailAndPassword,
  createUserWithEmailAndPassword
} from 'firebase/auth';
import { auth } from '../firebase';
import {
  getOrCreateUniversalProfile,
  getUniversalProfile
} from '../services/dataService';
import {
  Building2,
  Globe,
  ShieldCheck,
  Sparkles,
  ArrowRight,
  Store
} from 'lucide-react';

export default function AuthScreen({ onAuthenticated, onDemoStart }) {
  const [mode, setMode] = useState('universal'); // 'universal' | 'mecpos'
  const [isRegister, setIsRegister] = useState(true);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [businessName, setBusinessName] = useState('');
  const [currency, setCurrency] = useState('LKR');
  const [storeId, setStoreId] = useState('mec-book-shop');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  async function handleSubmit(e) {
    e.preventDefault();
    setError('');
    setLoading(true);
    try {
      if (mode === 'mecpos') {
        if (!storeId.trim()) throw new Error('Please enter your MECPOS Store ID');
        const cred = await signInWithEmailAndPassword(auth, email.trim(), password);
        onAuthenticated({
          uid: cred.user.uid,
          email: cred.user.email,
          mode: 'mecpos',
          workspaceId: storeId.trim(),
          businessName: `MECPOS Store (${storeId.trim()})`,
          currency: 'LKR'
        });
      } else {
        if (isRegister) {
          if (!businessName.trim()) throw new Error('Please enter your Business or Account Name');
          const cred = await createUserWithEmailAndPassword(auth, email.trim(), password);
          const profile = await getOrCreateUniversalProfile(cred.user.uid, {
            businessName: businessName.trim(),
            email: cred.user.email,
            currency
          });
          onAuthenticated({
            uid: cred.user.uid,
            email: cred.user.email,
            mode: 'universal',
            workspaceId: profile.workspaceId,
            businessName: profile.businessName,
            currency: profile.currency || currency
          });
        } else {
          const cred = await signInWithEmailAndPassword(auth, email.trim(), password);
          let profile = await getUniversalProfile(cred.user.uid);
          if (!profile) {
            profile = await getOrCreateUniversalProfile(cred.user.uid, {
              businessName: cred.user.email.split('@')[0],
              email: cred.user.email,
              currency: 'LKR'
            });
          }
          onAuthenticated({
            uid: cred.user.uid,
            email: cred.user.email,
            mode: 'universal',
            workspaceId: profile.workspaceId,
            businessName: profile.businessName,
            currency: profile.currency || 'LKR'
          });
        }
      }
    } catch (err) {
      setError(err.message || 'Authentication failed');
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="auth-shell">
      <div className="auth-card">
        <div className="brand-row">
          <div className="brand-icon">CF</div>
          <div>
            <div className="brand-title">MEC ChequeFlow</div>
            <div className="brand-sub">
              Universal Cheque, Supplier Bill &amp; Bank Management System
            </div>
          </div>
        </div>

        <div className="mode-tabs">
          <button
            type="button"
            className={`mode-tab ${mode === 'universal' ? 'active' : ''}`}
            onClick={() => {
              setMode('universal');
              setError('');
            }}
          >
            <Globe size={16} />
            Universal Account
          </button>
          <button
            type="button"
            className={`mode-tab ${mode === 'mecpos' ? 'active' : ''}`}
            onClick={() => {
              setMode('mecpos');
              setError('');
            }}
          >
            <Store size={16} />
            MECPOS Merchant
          </button>
        </div>

        {error && <div className="error-box">{error}</div>}

        <form onSubmit={handleSubmit}>
          {mode === 'mecpos' ? (
            <>
              <div className="field">
                <label>MECPOS Store ID</label>
                <input
                  className="input mono"
                  value={storeId}
                  onChange={(e) => setStoreId(e.target.value)}
                  placeholder="e.g. mec-book-shop"
                  required
                />
              </div>
              <div className="field">
                <label>Merchant Email</label>
                <input
                  className="input"
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="merchant@example.com"
                  required
                />
              </div>
              <div className="field">
                <label>Password</label>
                <input
                  className="input"
                  type="password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="••••••••"
                  required
                />
              </div>
              <p style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', marginBottom: 16 }}>
                Connects directly to your MECPOS Supplier Invoices, Suppliers, and Bank Management System in real time.
              </p>
            </>
          ) : (
            <>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 14 }}>
                <span style={{ fontSize: '0.85rem', fontWeight: 600 }}>
                  {isRegister ? 'Create Standalone Universal Account' : 'Sign In to Universal Account'}
                </span>
                <button
                  type="button"
                  className="btn btn-ghost btn-sm"
                  onClick={() => setIsRegister(!isRegister)}
                >
                  {isRegister ? 'Have an account? Sign In' : 'New user? Register'}
                </button>
              </div>

              {isRegister && (
                <div className="form-grid">
                  <div className="field">
                    <label>Business / Company Name</label>
                    <input
                      className="input"
                      value={businessName}
                      onChange={(e) => setBusinessName(e.target.value)}
                      placeholder="e.g. Apex Trading (Pvt) Ltd"
                      required
                    />
                  </div>
                  <div className="field">
                    <label>Currency</label>
                    <select value={currency} onChange={(e) => setCurrency(e.target.value)}>
                      <option value="LKR">LKR (Rs.)</option>
                      <option value="USD">USD ($)</option>
                      <option value="EUR">EUR (€)</option>
                      <option value="GBP">GBP (£)</option>
                      <option value="INR">INR (₹)</option>
                    </select>
                  </div>
                </div>
              )}

              <div className="field">
                <label>Email Address</label>
                <input
                  className="input"
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="you@company.com"
                  required
                />
              </div>
              <div className="field">
                <label>Password</label>
                <input
                  className="input"
                  type="password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="Minimum 6 characters"
                  required
                />
              </div>
            </>
          )}

          <button
            type="submit"
            className="btn btn-primary"
            style={{ width: '100%', padding: '12px', marginTop: 6 }}
            disabled={loading}
          >
            {loading
              ? 'Connecting...'
              : mode === 'mecpos'
                ? 'Connect MECPOS Store'
                : isRegister
                  ? 'Create Universal Account'
                  : 'Sign In'}
            <ArrowRight size={16} />
          </button>
        </form>

        <div
          style={{
            marginTop: 20,
            paddingTop: 18,
            borderTop: '1px solid var(--border)',
            display: 'flex',
            flexDirection: 'column',
            gap: 10
          }}
        >
          <button
            type="button"
            className="btn btn-ghost"
            style={{ width: '100%' }}
            onClick={onDemoStart}
          >
            <Sparkles size={16} color="#f59e0b" />
            Try Instant Demo Sandbox (No Login Required)
          </button>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6, fontSize: '0.75rem', color: 'var(--text-muted)' }}>
            <ShieldCheck size={14} />
            Works standalone for any business or synced with MECPOS
          </div>
        </div>
      </div>
    </div>
  );
}
