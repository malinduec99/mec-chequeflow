import React, { useState } from 'react';
import { X, FileCheck2 } from 'lucide-react';
import { getTodayStr } from '../services/dataService';

export default function ChequeModal({
  isOpen,
  onClose,
  onSave,
  suppliers,
  bankAccounts,
  isMecposMode
}) {
  const defaultAcc =
    bankAccounts.find((a) => a.isChequeDefault) ||
    bankAccounts.find((a) => a.isDefault) ||
    bankAccounts[0] ||
    null;

  const [direction, setDirection] = useState('Issued');
  const [chequeNumber, setChequeNumber] = useState('');
  const [chequeDate, setChequeDate] = useState(getTodayStr());
  const [issueDate, setIssueDate] = useState(getTodayStr());
  const [amount, setAmount] = useState('');
  const [supplierId, setSupplierId] = useState('');
  const [partyName, setPartyName] = useState('');
  const [invoiceNo, setInvoiceNo] = useState('');
  const [invoiceDate, setInvoiceDate] = useState(getTodayStr());
  const [bankAccountId, setBankAccountId] = useState(defaultAcc?.docId || '');
  const [crossed, setCrossed] = useState(true);
  const [notes, setNotes] = useState('');
  const [syncSupplierInvoice, setSyncSupplierInvoice] = useState(true);
  const [saving, setSaving] = useState(false);

  if (!isOpen) return null;

  function handleSupplierChange(id) {
    setSupplierId(id);
    const found = suppliers.find((s) => s.docId === id);
    if (found) setPartyName(found.name || '');
  }

  async function handleSubmit(e) {
    e.preventDefault();
    if (!chequeNumber.trim() || !partyName.trim() || !amount) return;
    setSaving(true);
    try {
      const selectedAcc = bankAccounts.find((a) => a.docId === bankAccountId) || defaultAcc;
      await onSave(
        {
          direction,
          chequeNumber: chequeNumber.trim(),
          chequeDate,
          issueDate,
          amount: parseFloat(amount),
          supplierId,
          partyName: partyName.trim(),
          invoiceNo: invoiceNo.trim(),
          invoiceDate,
          bankAccountId: selectedAcc?.docId || '',
          bankName: selectedAcc?.bankName || '',
          accountNo: selectedAcc?.accountNo || '',
          status: 'Pending',
          crossed,
          notes: notes.trim()
        },
        syncSupplierInvoice && direction === 'Issued'
      );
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
            <FileCheck2 size={20} color="#6366f1" />
            New Cheque &amp; Bill Entry
          </div>
          <button type="button" className="btn btn-ghost btn-sm" onClick={onClose}>
            <X size={16} />
          </button>
        </div>

        <form onSubmit={handleSubmit}>
          <div className="mode-tabs" style={{ marginBottom: 18 }}>
            <button
              type="button"
              className={`mode-tab ${direction === 'Issued' ? 'active' : ''}`}
              onClick={() => setDirection('Issued')}
            >
              Issued (Supplier Bill / Payable)
            </button>
            <button
              type="button"
              className={`mode-tab ${direction === 'Received' ? 'active' : ''}`}
              onClick={() => setDirection('Received')}
            >
              Received (Customer / Receivable)
            </button>
          </div>

          <div className="form-grid">
            <div className="field">
              <label>Cheque Number *</label>
              <input
                className="input mono"
                value={chequeNumber}
                onChange={(e) => setChequeNumber(e.target.value)}
                placeholder="e.g. 482915"
                required
              />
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
                placeholder="0.00"
                required
              />
            </div>

            <div className="field">
              <label>Cheque Date (Maturity / PD Date) *</label>
              <input
                className="input"
                type="date"
                value={chequeDate}
                onChange={(e) => setChequeDate(e.target.value)}
                required
              />
            </div>

            <div className="field">
              <label>Issue / Received Date</label>
              <input
                className="input"
                type="date"
                value={issueDate}
                onChange={(e) => setIssueDate(e.target.value)}
              />
            </div>
          </div>

          <div className="form-grid">
            {direction === 'Issued' && suppliers.length > 0 && (
              <div className="field">
                <label>Select Supplier (Optional)</label>
                <select value={supplierId} onChange={(e) => handleSupplierChange(e.target.value)}>
                  <option value="">-- Custom / Type Below --</option>
                  {suppliers.map((s) => (
                    <option key={s.docId} value={s.docId}>
                      {s.name}
                    </option>
                  ))}
                </select>
              </div>
            )}

            <div className="field">
              <label>{direction === 'Issued' ? 'Supplier / Payee Name *' : 'Customer / Drawer Name *'}</label>
              <input
                className="input"
                value={partyName}
                onChange={(e) => setPartyName(e.target.value)}
                placeholder={direction === 'Issued' ? 'Supplier name' : 'Customer name'}
                required
              />
            </div>
          </div>

          <div className="form-grid">
            <div className="field">
              <label>Supplier Invoice / Bill No</label>
              <input
                className="input mono"
                value={invoiceNo}
                onChange={(e) => setInvoiceNo(e.target.value)}
                placeholder="e.g. INV-2026-102"
              />
            </div>

            <div className="field">
              <label>Invoice Date</label>
              <input
                className="input"
                type="date"
                value={invoiceDate}
                onChange={(e) => setInvoiceDate(e.target.value)}
              />
            </div>

            <div className="field">
              <label>Linked Bank Account (Bank Management)</label>
              <select
                value={bankAccountId}
                onChange={(e) => setBankAccountId(e.target.value)}
              >
                {bankAccounts.length === 0 && <option value="">No Bank Accounts Added</option>}
                {bankAccounts.map((acc) => (
                  <option key={acc.docId} value={acc.docId}>
                    {acc.bankName} ({acc.accountNo})
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div className="field">
            <label>Notes / Remarks</label>
            <input
              className="input"
              value={notes}
              onChange={(e) => setNotes(e.target.value)}
              placeholder="Stock batch, settlement remarks, etc."
            />
          </div>

          <div style={{ display: 'flex', gap: 18, flexWrap: 'wrap', marginBottom: 18 }}>
            <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: '0.84rem', cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={crossed}
                onChange={(e) => setCrossed(e.target.checked)}
              />
              Crossed / A/C Payee Only
            </label>

            {direction === 'Issued' && (
              <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: '0.84rem', cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={syncSupplierInvoice}
                  onChange={(e) => setSyncSupplierInvoice(e.target.checked)}
                />
                {isMecposMode
                  ? 'Also create Supplier Invoice in MECPOS'
                  : 'Record in Supplier Bills Ledger'}
              </label>
            )}
          </div>

          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 10 }}>
            <button type="button" className="btn btn-ghost" onClick={onClose}>
              Cancel
            </button>
            <button type="submit" className="btn btn-primary" disabled={saving}>
              {saving ? 'Saving...' : 'Save Cheque Entry'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
