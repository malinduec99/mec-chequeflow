import React, { useState } from 'react';
import { X, Landmark } from 'lucide-react';
import { getTodayStr } from '../services/dataService';

export function AddBankModal({ isOpen, onClose, onSave }) {
  const [bankName, setBankName] = useState('');
  const [branch, setBranch] = useState('');
  const [accountNo, setAccountNo] = useState('');
  const [holderName, setHolderName] = useState('');
  const [accountType, setAccountType] = useState('Current');
  const [balance, setBalance] = useState('');
  const [isChequeDefault, setIsChequeDefault] = useState(true);
  const [saving, setSaving] = useState(false);

  if (!isOpen) return null;

  async function handleSubmit(e) {
    e.preventDefault();
    if (!bankName.trim() || !accountNo.trim()) return;
    setSaving(true);
    try {
      await onSave({
        bankName,
        branch,
        accountNo,
        holderName,
        accountType,
        balance: parseFloat(balance) || 0,
        isChequeDefault
      });
      onClose();
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" onClick={(e) => e.stopPropagation()}>
        <div className="card-header">
          <div className="card-title">
            <Landmark size={20} color="#10b981" />
            Add Bank Account
          </div>
          <button type="button" className="btn btn-ghost btn-sm" onClick={onClose}>
            <X size={16} />
          </button>
        </div>

        <form onSubmit={handleSubmit}>
          <div className="form-grid">
            <div className="field">
              <label>Bank Name *</label>
              <input
                className="input"
                value={bankName}
                onChange={(e) => setBankName(e.target.value)}
                placeholder="e.g. Commercial Bank"
                required
              />
            </div>
            <div className="field">
              <label>Branch</label>
              <input
                className="input"
                value={branch}
                onChange={(e) => setBranch(e.target.value)}
                placeholder="e.g. Colombo Fort"
              />
            </div>
            <div className="field">
              <label>Account Number *</label>
              <input
                className="input mono"
                value={accountNo}
                onChange={(e) => setAccountNo(e.target.value)}
                placeholder="e.g. 1004589201"
                required
              />
            </div>
            <div className="field">
              <label>Account Type</label>
              <select value={accountType} onChange={(e) => setAccountType(e.target.value)}>
                <option value="Current">Current (Cheque Account)</option>
                <option value="Savings">Savings</option>
                <option value="OD">Overdraft (OD)</option>
              </select>
            </div>
            <div className="field">
              <label>Account Holder / Label</label>
              <input
                className="input"
                value={holderName}
                onChange={(e) => setHolderName(e.target.value)}
                placeholder="e.g. Main Operations A/C"
              />
            </div>
            <div className="field">
              <label>Opening / Current Balance</label>
              <input
                className="input mono"
                type="number"
                step="0.01"
                value={balance}
                onChange={(e) => setBalance(e.target.value)}
                placeholder="0.00"
              />
            </div>
          </div>

          <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: '0.84rem', marginBottom: 18, cursor: 'pointer' }}>
            <input
              type="checkbox"
              checked={isChequeDefault}
              onChange={(e) => setIsChequeDefault(e.target.checked)}
            />
            Set as Default Cheque Clearing Account
          </label>

          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 10 }}>
            <button type="button" className="btn btn-ghost" onClick={onClose}>
              Cancel
            </button>
            <button type="submit" className="btn btn-emerald" disabled={saving}>
              {saving ? 'Saving...' : 'Add Bank Account'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

export function BankTxModal({ isOpen, onClose, onSave, bankAccounts }) {
  const [accountId, setAccountId] = useState(bankAccounts[0]?.docId || '');
  const [type, setType] = useState('Credit');
  const [amount, setAmount] = useState('');
  const [referenceNo, setReferenceNo] = useState('');
  const [description, setDescription] = useState('');
  const [date, setDate] = useState(getTodayStr());
  const [saving, setSaving] = useState(false);

  if (!isOpen) return null;

  async function handleSubmit(e) {
    e.preventDefault();
    const account = bankAccounts.find((a) => a.docId === accountId) || bankAccounts[0];
    if (!account || !amount) return;
    setSaving(true);
    try {
      await onSave({ account, type, amount: parseFloat(amount), referenceNo, description, date });
      onClose();
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" onClick={(e) => e.stopPropagation()}>
        <div className="card-header">
          <div className="card-title">
            <Landmark size={20} color="#6366f1" />
            Record Bank Deposit / Withdrawal
          </div>
          <button type="button" className="btn btn-ghost btn-sm" onClick={onClose}>
            <X size={16} />
          </button>
        </div>

        <form onSubmit={handleSubmit}>
          <div className="mode-tabs" style={{ marginBottom: 16 }}>
            <button
              type="button"
              className={`mode-tab ${type === 'Credit' ? 'active' : ''}`}
              onClick={() => setType('Credit')}
            >
              Deposit (Credit +)
            </button>
            <button
              type="button"
              className={`mode-tab ${type === 'Debit' ? 'active' : ''}`}
              onClick={() => setType('Debit')}
            >
              Withdrawal (Debit -)
            </button>
          </div>

          <div className="form-grid">
            <div className="field">
              <label>Bank Account *</label>
              <select value={accountId} onChange={(e) => setAccountId(e.target.value)}>
                {bankAccounts.map((acc) => (
                  <option key={acc.docId} value={acc.docId}>
                    {acc.bankName} ({acc.accountNo})
                  </option>
                ))}
              </select>
            </div>
            <div className="field">
              <label>Amount *</label>
              <input
                className="input mono"
                type="number"
                step="0.01"
                min="0.01"
                value={amount}
                onChange={(e) => setAmount(e.target.value)}
                required
              />
            </div>
            <div className="field">
              <label>Date</label>
              <input
                className="input"
                type="date"
                value={date}
                onChange={(e) => setDate(e.target.value)}
              />
            </div>
            <div className="field">
              <label>Reference No</label>
              <input
                className="input mono"
                value={referenceNo}
                onChange={(e) => setReferenceNo(e.target.value)}
                placeholder="Slip / Ref No"
              />
            </div>
          </div>

          <div className="field">
            <label>Description</label>
            <input
              className="input"
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              placeholder="Cash deposit, bank charges, transfer..."
            />
          </div>

          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 10 }}>
            <button type="button" className="btn btn-ghost" onClick={onClose}>
              Cancel
            </button>
            <button type="submit" className="btn btn-primary" disabled={saving}>
              {saving ? 'Recording...' : 'Record Transaction'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
