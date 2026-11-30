import React, { useEffect, useMemo, useState } from 'react';
import { signOut } from 'firebase/auth';
import { auth } from './firebase';
import AuthScreen from './components/AuthScreen';
import ChequeModal from './components/ChequeModal';
import { AddBankModal, BankTxModal } from './components/BankModal';
import SupplierModal from './components/SupplierModal';
import {
  addBankAccount,
  addChequeEntry,
  addDaysStr,
  addSupplier,
  deleteBankAccount,
  deleteChequeFirestore,
  exportChequesToCSV,
  getTodayStr,
  loadDemoState,
  normalizeDateStr,
  recordManualBankTransaction,
  resetDemoState,
  saveDemoState,
  subscribeWorkspace,
  updateBankAccount,
  updateChequeStatusFirestore
} from './services/dataService';
import {
  AlertTriangle,
  ArrowDownLeft,
  ArrowUpRight,
  Ban,
  Building2,
  CheckCircle2,
  Clock,
  Download,
  FileCheck2,
  Landmark,
  LayoutDashboard,
  LogOut,
  Plus,
  RefreshCw,
  Search,
  Trash2,
  Users,
  Wallet
} from 'lucide-react';

function fmtMoney(val, currency = 'LKR') {
  const n = Number(val) || 0;
  return `${currency} ${n.toLocaleString('en-US', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2
  })}`;
}

export default function App() {
  const [session, setSession] = useState(null); // { mode: 'demo'|'mecpos'|'universal', workspaceId, businessName, email, currency }
  const [activeTab, setActiveTab] = useState('dashboard');

  // Core Data State
  const [bankAccounts, setBankAccounts] = useState([]);
  const [transactions, setTransactions] = useState([]);
  const [suppliers, setSuppliers] = useState([]);
  const [chequesRaw, setChequesRaw] = useState([]);
  const [supplierInvoices, setSupplierInvoices] = useState([]);

  // Modals
  const [showChequeModal, setShowChequeModal] = useState(false);
  const [showBankModal, setShowBankModal] = useState(false);
  const [showTxModal, setShowTxModal] = useState(false);
  const [showSupplierModal, setShowSupplierModal] = useState(false);

  // Filters
  const [searchTerm, setSearchTerm] = useState('');
  const [dirFilter, setDirFilter] = useState('All');
  const [statusFilter, setStatusFilter] = useState('All');
  const [dueFilter, setDueFilter] = useState('All');
  const [toast, setToast] = useState(null);

  function showToast(msg, type = 'info') {
    setToast({ msg, type });
    setTimeout(() => setToast(null), 3600);
  }

  // Subscribe to Firestore when in mecpos or universal mode
  useEffect(() => {
    if (!session) return;
    if (session.mode === 'demo') {
      const d = loadDemoState();
      setBankAccounts(d.bank_accounts || []);
      setTransactions(d.bank_transactions || []);
      setSuppliers(d.suppliers || []);
      setChequesRaw(d.cheques || []);
      setSupplierInvoices([]);
      return;
    }

    const unsub = subscribeWorkspace(session.workspaceId, {
      onBankAccounts: setBankAccounts,
      onTransactions: setTransactions,
      onSuppliers: setSuppliers,
      onCheques: setChequesRaw,
      onSupplierInvoices: setSupplierInvoices
    });
    return () => unsub();
  }, [session]);

  // Merge dedicated `cheques` + MECPOS `supplierInvoices` with cheque info
  const allCheques = useMemo(() => {
    const linkedInvIds = new Set(
      chequesRaw.map((c) => c.linkedSupplierInvoiceId).filter(Boolean)
    );

    const invCheques = supplierInvoices
      .filter((inv) => {
        if (linkedInvIds.has(inv.docId)) return false;
        const isChq =
          (inv.paymentMethod || '').toLowerCase() === 'cheque' ||
          !!inv.chequeDate ||
          !!inv.chequeNumber;
        return isChq;
      })
      .map((inv) => ({
        docId: inv.docId,
        sourceCollection: 'supplierInvoices',
        direction: 'Issued',
        chequeNumber: inv.chequeNumber || inv.chequeNo || 'N/A',
        chequeDate: normalizeDateStr(inv.chequeDate),
        issueDate: normalizeDateStr(inv.invoiceDate || inv.date),
        amount: parseFloat(inv.totalAmount || inv.grandTotal || inv.amount || 0),
        partyName: inv.supplierName || inv.supplier || 'Supplier',
        supplierId: inv.supplierId || '',
        invoiceNo: inv.invoiceNo || inv.billNo || '',
        invoiceDate: normalizeDateStr(inv.invoiceDate || inv.date),
        bankAccountId: inv.bankAccountId || '',
        bankName: inv.bankName || '',
        accountNo: inv.accountNo || '',
        status:
          inv.chequeStatus ||
          ((inv.status || '').toLowerCase() === 'paid' ||
          (inv.status || '').toLowerCase() === 'settled'
            ? 'Cleared'
            : 'Pending'),
        crossed: true,
        notes: inv.notes || 'Synced from MECPOS Supplier Invoice'
      }));

    return [...chequesRaw, ...invCheques].sort((a, b) =>
      (a.chequeDate || '9999-99-99').localeCompare(b.chequeDate || '9999-99-99')
    );
  }, [chequesRaw, supplierInvoices]);

  const today = getTodayStr();
  const next7 = addDaysStr(7);

  // KPIs
  const stats = useMemo(() => {
    const totalBankBalance = bankAccounts.reduce(
      (s, a) => s + (parseFloat(a.balance) || 0),
      0
    );

    const pendingIssued = allCheques.filter(
      (c) =>
        (c.direction || 'Issued') === 'Issued' &&
        (c.status === 'Pending' || c.status === 'Deposited')
    );
    const pendingReceived = allCheques.filter(
      (c) =>
        c.direction === 'Received' &&
        (c.status === 'Pending' || c.status === 'Deposited')
    );

    const dueTodayOrOverdue = allCheques.filter(
      (c) =>
        (c.status === 'Pending' || c.status === 'Deposited') &&
        c.chequeDate &&
        c.chequeDate <= today
    );

    const dueNext7Issued = pendingIssued.filter(
      (c) => c.chequeDate && c.chequeDate <= next7
    );

    const bouncedCount = allCheques.filter((c) => c.status === 'Bounced').length;

    return {
      totalBankBalance,
      pendingIssuedTotal: pendingIssued.reduce((s, c) => s + (Number(c.amount) || 0), 0),
      pendingIssuedCount: pendingIssued.length,
      pendingReceivedTotal: pendingReceived.reduce((s, c) => s + (Number(c.amount) || 0), 0),
      pendingReceivedCount: pendingReceived.length,
      dueTodayOrOverdue,
      dueTodayTotal: dueTodayOrOverdue.reduce((s, c) => s + (Number(c.amount) || 0), 0),
      dueNext7IssuedTotal: dueNext7Issued.reduce((s, c) => s + (Number(c.amount) || 0), 0),
      bouncedCount
    };
  }, [allCheques, bankAccounts, today, next7]);

  // Filtered Cheques
  const filteredCheques = useMemo(() => {
    return allCheques.filter((c) => {
      if (dirFilter !== 'All' && (c.direction || 'Issued') !== dirFilter) return false;
      if (statusFilter !== 'All' && c.status !== statusFilter) return false;
      if (dueFilter === 'Today' && c.chequeDate !== today) return false;
      if (
        dueFilter === 'Overdue' &&
        !(
          c.chequeDate &&
          c.chequeDate < today &&
          (c.status === 'Pending' || c.status === 'Deposited')
        )
      )
        return false;
      if (dueFilter === 'Next7' && !(c.chequeDate >= today && c.chequeDate <= next7))
        return false;

      if (searchTerm.trim()) {
        const q = searchTerm.toLowerCase();
        const hay = `${c.chequeNumber} ${c.partyName} ${c.invoiceNo} ${c.bankName} ${c.notes}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [allCheques, dirFilter, statusFilter, dueFilter, searchTerm, today, next7]);

  // Demo helpers
  function mutateDemo(updater) {
    const current = {
      bank_accounts: [...bankAccounts],
      bank_transactions: [...transactions],
      suppliers: [...suppliers],
      cheques: [...chequesRaw]
    };
    const next = updater(current);
    saveDemoState(next);
    setBankAccounts(next.bank_accounts);
    setTransactions(next.bank_transactions);
    setSuppliers(next.suppliers);
    setChequesRaw(next.cheques);
  }

  // Action Handlers
  async function handleSaveCheque(chequeData, syncSupplierInv) {
    if (session.mode === 'demo') {
      mutateDemo((st) => ({
        ...st,
        cheques: [
          { ...chequeData, docId: `demo_chq_${Date.now()}` },
          ...st.cheques
        ]
      }));
      showToast(`Cheque #${chequeData.chequeNumber} saved`, 'success');
      return;
    }
    await addChequeEntry(session.workspaceId, chequeData, syncSupplierInv);
    showToast(`Cheque #${chequeData.chequeNumber} saved & synced`, 'success');
  }

  async function handleStatusChange(cheque, newStatus) {
    let bounceReason = '';
    if (newStatus === 'Bounced') {
      bounceReason = window.prompt('Enter reason for cheque bounce / return:', 'Insufficient funds') || 'Returned by bank';
    }

    const linkedBank =
      bankAccounts.find((a) => a.docId === cheque.bankAccountId) ||
      bankAccounts.find((a) => a.isChequeDefault) ||
      bankAccounts[0] ||
      null;

    if (newStatus === 'Cleared' && !linkedBank) {
      showToast('Please add a Bank Account first to clear cheques', 'error');
      return;
    }

    if (session.mode === 'demo') {
      mutateDemo((st) => {
        const prevStatus = cheque.status;
        const amt = Number(cheque.amount) || 0;
        const isIssued = (cheque.direction || 'Issued') === 'Issued';

        const nextCheques = st.cheques.map((c) =>
          c.docId === cheque.docId
            ? {
                ...c,
                status: newStatus,
                bounceReason,
                clearedDate: newStatus === 'Cleared' ? today : c.clearedDate
              }
            : c
        );

        let nextAccounts = st.bank_accounts;
        let nextTxs = st.bank_transactions;

        if (newStatus === 'Cleared' && prevStatus !== 'Cleared' && linkedBank) {
          const delta = isIssued ? -amt : amt;
          nextAccounts = st.bank_accounts.map((a) =>
            a.docId === linkedBank.docId ? { ...a, balance: (Number(a.balance) || 0) + delta } : a
          );
          nextTxs = [
            {
              docId: `demo_tx_${Date.now()}`,
              accountId: linkedBank.docId,
              bankName: linkedBank.bankName,
              accountNo: linkedBank.accountNo,
              type: isIssued ? 'Debit' : 'Credit',
              amount: amt,
              description: `Cheque #${cheque.chequeNumber} Cleared — ${cheque.partyName}${cheque.invoiceNo ? ` (${cheque.invoiceNo})` : ''}`,
              referenceNo: cheque.chequeNumber,
              source: 'Cheque',
              date: today,
              isReconciled: true
            },
            ...st.bank_transactions
          ];
        } else if (prevStatus === 'Cleared' && newStatus === 'Bounced' && linkedBank) {
          const reverseDelta = isIssued ? amt : -amt;
          nextAccounts = st.bank_accounts.map((a) =>
            a.docId === linkedBank.docId ? { ...a, balance: (Number(a.balance) || 0) + reverseDelta } : a
          );
          nextTxs = [
            {
              docId: `demo_tx_${Date.now()}`,
              accountId: linkedBank.docId,
              bankName: linkedBank.bankName,
              accountNo: linkedBank.accountNo,
              type: isIssued ? 'Credit' : 'Debit',
              amount: amt,
              description: `Cheque #${cheque.chequeNumber} Bounced Reversal — ${bounceReason}`,
              referenceNo: cheque.chequeNumber,
              source: 'Cheque Reversal',
              date: today,
              isReconciled: true
            },
            ...st.bank_transactions
          ];
        }

        return {
          ...st,
          cheques: nextCheques,
          bank_accounts: nextAccounts,
          bank_transactions: nextTxs
        };
      });
      showToast(`Cheque #${cheque.chequeNumber} marked as ${newStatus}`, 'success');
      return;
    }

    await updateChequeStatusFirestore(
      session.workspaceId,
      cheque,
      newStatus,
      linkedBank,
      bounceReason,
      session.email || 'User'
    );
    showToast(`Cheque #${cheque.chequeNumber} marked as ${newStatus}`, 'success');
  }

  async function handleDeleteCheque(cheque) {
    if (!window.confirm(`Delete Cheque #${cheque.chequeNumber}?`)) return;
    if (session.mode === 'demo') {
      mutateDemo((st) => ({
        ...st,
        cheques: st.cheques.filter((c) => c.docId !== cheque.docId)
      }));
      return;
    }
    try {
      await deleteChequeFirestore(session.workspaceId, cheque);
      showToast('Cheque deleted', 'info');
    } catch (e) {
      showToast(e.message, 'error');
    }
  }

  async function handleAddBank(accData) {
    if (session.mode === 'demo') {
      mutateDemo((st) => ({
        ...st,
        bank_accounts: [
          ...st.bank_accounts,
          { ...accData, docId: `demo_acc_${Date.now()}` }
        ]
      }));
      showToast(`${accData.bankName} account added`, 'success');
      return;
    }
    await addBankAccount(session.workspaceId, accData);
    showToast(`${accData.bankName} account added`, 'success');
  }

  async function handleBankTx(txData) {
    if (session.mode === 'demo') {
      mutateDemo((st) => {
        const delta = txData.type === 'Credit' ? txData.amount : -txData.amount;
        return {
          ...st,
          bank_accounts: st.bank_accounts.map((a) =>
            a.docId === txData.account.docId
              ? { ...a, balance: (Number(a.balance) || 0) + delta }
              : a
          ),
          bank_transactions: [
            {
              docId: `demo_tx_${Date.now()}`,
              accountId: txData.account.docId,
              bankName: txData.account.bankName,
              accountNo: txData.account.accountNo,
              type: txData.type,
              amount: txData.amount,
              description: txData.description || `${txData.type} Entry`,
              referenceNo: txData.referenceNo || `TX-${Date.now().toString().slice(-5)}`,
              source: txData.type === 'Credit' ? 'Deposit' : 'Withdrawal',
              date: txData.date,
              isReconciled: true
            },
            ...st.bank_transactions
          ]
        };
      });
      showToast('Bank transaction recorded', 'success');
      return;
    }
    await recordManualBankTransaction(session.workspaceId, {
      ...txData,
      staffName: session.email || 'User'
    });
    showToast('Bank transaction recorded', 'success');
  }

  async function handleSetDefaultChequeBank(acc) {
    if (session.mode === 'demo') {
      mutateDemo((st) => ({
        ...st,
        bank_accounts: st.bank_accounts.map((a) => ({
          ...a,
          isChequeDefault: a.docId === acc.docId
        }))
      }));
      return;
    }
    for (const a of bankAccounts) {
      await updateBankAccount(session.workspaceId, a.docId, {
        isChequeDefault: a.docId === acc.docId
      });
    }
    showToast(`${acc.bankName} set as Default Cheque Account`, 'success');
  }

  async function handleDeleteBank(acc) {
    if (!window.confirm(`Remove ${acc.bankName} (${acc.accountNo})?`)) return;
    if (session.mode === 'demo') {
      mutateDemo((st) => ({
        ...st,
        bank_accounts: st.bank_accounts.filter((a) => a.docId !== acc.docId)
      }));
      return;
    }
    await deleteBankAccount(session.workspaceId, acc.docId);
  }

  async function handleAddSupplier(supData) {
    if (session.mode === 'demo') {
      mutateDemo((st) => ({
        ...st,
        suppliers: [...st.suppliers, { ...supData, docId: `demo_sup_${Date.now()}` }]
      }));
      showToast(`Supplier ${supData.name} added`, 'success');
      return;
    }
    await addSupplier(session.workspaceId, supData);
    showToast(`Supplier ${supData.name} added`, 'success');
  }

  async function handleLogout() {
    if (session?.mode !== 'demo') {
      try {
        await signOut(auth);
      } catch (e) {}
    }
    setSession(null);
  }

  if (!session) {
    return (
      <AuthScreen
        onAuthenticated={(sess) => setSession(sess)}
        onDemoStart={() =>
          setSession({
            mode: 'demo',
            workspaceId: 'demo',
            businessName: 'Demo Business Sandbox',
            email: 'demo@chequeflow.local',
            currency: 'LKR'
          })
        }
      />
    );
  }

  const currency = session.currency || 'LKR';

  const statusBadge = (status) => {
    const s = (status || 'Pending').toLowerCase();
    if (s === 'cleared' || s === 'paid') return <span className="badge badge-cleared">Cleared</span>;
    if (s === 'deposited') return <span className="badge badge-deposited">Deposited</span>;
    if (s === 'bounced') return <span className="badge badge-bounced">Bounced</span>;
    if (s === 'cancelled' || s === 'void') return <span className="badge badge-cancelled">Cancelled</span>;
    return <span className="badge badge-pending">Pending</span>;
  };

  return (
    <div className="app-layout">
      {/* Sidebar */}
      <aside className="sidebar">
        <div className="brand-row" style={{ marginBottom: 4 }}>
          <div className="brand-icon" style={{ width: 38, height: 38, fontSize: '0.9rem' }}>
            CF
          </div>
          <div>
            <div className="brand-title" style={{ fontSize: '1.1rem' }}>MEC ChequeFlow</div>
            <div className="brand-sub" style={{ fontSize: '0.72rem' }}>Cheque &amp; Bank Suite</div>
          </div>
        </div>

        <div className="workspace-badge">
          <span
            className={`workspace-pill ${
              session.mode === 'mecpos'
                ? 'pill-mecpos'
                : session.mode === 'demo'
                  ? 'pill-demo'
                  : 'pill-universal'
            }`}
          >
            {session.mode === 'mecpos'
              ? 'MECPOS Live Sync'
              : session.mode === 'demo'
                ? 'Demo Sandbox'
                : 'Universal Account'}
          </span>
          <div style={{ fontWeight: 700, fontSize: '0.9rem', marginBottom: 2 }}>
            {session.businessName}
          </div>
          <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)' }}>
            {session.email}
          </div>
        </div>

        <nav className="nav-list">
          <button
            className={`nav-item ${activeTab === 'dashboard' ? 'active' : ''}`}
            onClick={() => setActiveTab('dashboard')}
          >
            <LayoutDashboard size={18} />
            Dashboard
          </button>
          <button
            className={`nav-item ${activeTab === 'cheques' ? 'active' : ''}`}
            onClick={() => setActiveTab('cheques')}
          >
            <FileCheck2 size={18} />
            Cheque Register
            {stats.dueTodayOrOverdue.length > 0 && (
              <span className="nav-badge">{stats.dueTodayOrOverdue.length}</span>
            )}
          </button>
          <button
            className={`nav-item ${activeTab === 'banks' ? 'active' : ''}`}
            onClick={() => setActiveTab('banks')}
          >
            <Landmark size={18} />
            Bank Management
          </button>
          <button
            className={`nav-item ${activeTab === 'suppliers' ? 'active' : ''}`}
            onClick={() => setActiveTab('suppliers')}
          >
            <Users size={18} />
            Suppliers &amp; Bills
          </button>
        </nav>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
          {session.mode === 'demo' && (
            <button
              className="btn btn-ghost btn-sm"
              onClick={() => {
                const d = resetDemoState();
                setBankAccounts(d.bank_accounts);
                setTransactions(d.bank_transactions);
                setSuppliers(d.suppliers);
                setChequesRaw(d.cheques);
                showToast('Demo data reset', 'info');
              }}
            >
              <RefreshCw size={14} /> Reset Demo Data
            </button>
          )}
          <button className="btn btn-ghost btn-sm" onClick={handleLogout}>
            <LogOut size={14} /> Switch / Sign Out
          </button>
        </div>
      </aside>

      {/* Main Content */}
      <main className="main-area">
        <div className="topbar">
          <div>
            <h1 className="page-title">
              {activeTab === 'dashboard' && 'Cheque & Bank Command Center'}
              {activeTab === 'cheques' && 'Cheque & Supplier Bill Register'}
              {activeTab === 'banks' && 'Combined Bank Management System'}
              {activeTab === 'suppliers' && 'Suppliers & Bill Commitments'}
            </h1>
            <p className="page-sub">
              {session.mode === 'mecpos'
                ? `Synced with MECPOS Store: ${session.workspaceId}`
                : 'Universal Standard Cheque, Supplier Invoice & Bank Reconciliation'}
            </p>
          </div>

          <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap' }}>
            <button
              className="btn btn-ghost"
              onClick={() => exportChequesToCSV(filteredCheques, currency)}
            >
              <Download size={16} /> Export CSV
            </button>
            <button
              className="btn btn-primary"
              onClick={() => setShowChequeModal(true)}
            >
              <Plus size={16} /> Add Cheque / Bill
            </button>
          </div>
        </div>

        {/* Due Today / Overdue Alert Banner */}
        {stats.dueTodayOrOverdue.length > 0 && (
          <div className="alert-banner">
            <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
              <AlertTriangle size={22} color="#f59e0b" />
              <div>
                <div style={{ fontWeight: 700, fontSize: '0.95rem' }}>
                  {stats.dueTodayOrOverdue.length} Cheque(s) Due Today or Overdue —{' '}
                  <span className="num">{fmtMoney(stats.dueTodayTotal, currency)}</span>
                </div>
                <div style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
                  Review and mark as Cleared to automatically update your Bank Management System balance.
                </div>
              </div>
            </div>
            <button
              className="btn btn-emerald btn-sm"
              onClick={() => {
                setDueFilter('Today');
                setActiveTab('cheques');
              }}
            >
              View Due Cheques
            </button>
          </div>
        )}

        {/* DASHBOARD VIEW */}
        {activeTab === 'dashboard' && (
          <>
            <div className="kpi-grid">
              <div className="kpi-card">
                <div className="kpi-head">
                  <span>Total Bank Balance</span>
                  <Wallet size={18} color="#10b981" />
                </div>
                <div className="kpi-value num" style={{ color: '#10b981' }}>
                  {fmtMoney(stats.totalBankBalance, currency)}
                </div>
                <div className="kpi-foot">{bankAccounts.length} active bank account(s)</div>
              </div>

              <div className="kpi-card">
                <div className="kpi-head">
                  <span>Pending Supplier Cheques</span>
                  <ArrowUpRight size={18} color="#f43f5e" />
                </div>
                <div className="kpi-value num">
                  {fmtMoney(stats.pendingIssuedTotal, currency)}
                </div>
                <div className="kpi-foot">{stats.pendingIssuedCount} post-dated payable(s)</div>
              </div>

              <div className="kpi-card">
                <div className="kpi-head">
                  <span>Pending Customer Cheques</span>
                  <ArrowDownLeft size={18} color="#0ea5e9" />
                </div>
                <div className="kpi-value num">
                  {fmtMoney(stats.pendingReceivedTotal, currency)}
                </div>
                <div className="kpi-foot">{stats.pendingReceivedCount} receivable cheque(s)</div>
              </div>

              <div className="kpi-card">
                <div className="kpi-head">
                  <span>7-Day Payable Commitment</span>
                  <Clock size={18} color="#f59e0b" />
                </div>
                <div className="kpi-value num" style={{ color: stats.dueNext7IssuedTotal > stats.totalBankBalance ? '#f43f5e' : '#f8fafc' }}>
                  {fmtMoney(stats.dueNext7IssuedTotal, currency)}
                </div>
                <div className="kpi-foot">
                  {stats.dueNext7IssuedTotal > stats.totalBankBalance
                    ? 'Warning: Exceeds current bank balance!'
                    : 'Covered by current bank balance'}
                </div>
              </div>
            </div>

            <div className="card">
              <div className="card-header">
                <div className="card-title">
                  <Clock size={18} color="#f59e0b" />
                  Upcoming &amp; Due Cheques
                </div>
                <button
                  className="btn btn-ghost btn-sm"
                  onClick={() => setActiveTab('cheques')}
                >
                  Open Full Register
                </button>
              </div>
              <ChequeTable
                cheques={allCheques
                  .filter((c) => c.status === 'Pending' || c.status === 'Deposited')
                  .slice(0, 8)}
                currency={currency}
                today={today}
                statusBadge={statusBadge}
                onStatusChange={handleStatusChange}
                onDelete={handleDeleteCheque}
              />
            </div>
          </>
        )}

        {/* CHEQUE REGISTER VIEW */}
        {activeTab === 'cheques' && (
          <div className="card">
            <div className="filter-bar">
              <div style={{ position: 'relative', flex: 1, minWidth: 220 }}>
                <Search
                  size={15}
                  style={{ position: 'absolute', left: 12, top: 12, color: 'var(--text-muted)' }}
                />
                <input
                  className="input"
                  style={{ paddingLeft: 34, width: '100%' }}
                  placeholder="Search cheque #, supplier, invoice #, bank..."
                  value={searchTerm}
                  onChange={(e) => setSearchTerm(e.target.value)}
                />
              </div>
              <select value={dirFilter} onChange={(e) => setDirFilter(e.target.value)}>
                <option value="All">All Directions</option>
                <option value="Issued">Issued (Supplier)</option>
                <option value="Received">Received (Customer)</option>
              </select>
              <select value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)}>
                <option value="All">All Statuses</option>
                <option value="Pending">Pending</option>
                <option value="Deposited">Deposited</option>
                <option value="Cleared">Cleared</option>
                <option value="Bounced">Bounced</option>
                <option value="Cancelled">Cancelled</option>
              </select>
              <select value={dueFilter} onChange={(e) => setDueFilter(e.target.value)}>
                <option value="All">All Dates</option>
                <option value="Today">Due Today</option>
                <option value="Overdue">Overdue</option>
                <option value="Next7">Next 7 Days</option>
              </select>
            </div>

            <ChequeTable
              cheques={filteredCheques}
              currency={currency}
              today={today}
              statusBadge={statusBadge}
              onStatusChange={handleStatusChange}
              onDelete={handleDeleteCheque}
            />
          </div>
        )}

        {/* BANK MANAGEMENT SYSTEM VIEW */}
        {activeTab === 'banks' && (
          <>
            <div className="card-header">
              <div className="card-title">
                <Landmark size={18} color="#10b981" />
                Linked Bank Accounts
              </div>
              <div style={{ display: 'flex', gap: 10 }}>
                {bankAccounts.length > 0 && (
                  <button className="btn btn-ghost" onClick={() => setShowTxModal(true)}>
                    <Plus size={16} /> Deposit / Withdrawal
                  </button>
                )}
                <button className="btn btn-emerald" onClick={() => setShowBankModal(true)}>
                  <Plus size={16} /> Add Bank Account
                </button>
              </div>
            </div>

            <div className="bank-grid">
              {bankAccounts.map((acc) => (
                <div className="bank-card" key={acc.docId}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: 12 }}>
                    <div>
                      <div style={{ fontWeight: 800, fontSize: '1.05rem' }}>{acc.bankName}</div>
                      <div style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>
                        {acc.branch || acc.accountType || 'Current Account'}
                      </div>
                    </div>
                    {acc.isChequeDefault && (
                      <span className="badge badge-cleared">Default Cheque A/C</span>
                    )}
                  </div>

                  <div className="mono" style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', marginBottom: 12 }}>
                    A/C: {acc.accountNo} {acc.holderName ? `• ${acc.holderName}` : ''}
                  </div>

                  <div className="kpi-value num" style={{ color: '#10b981', marginBottom: 14 }}>
                    {fmtMoney(acc.balance, currency)}
                  </div>

                  <div style={{ display: 'flex', gap: 8 }}>
                    {!acc.isChequeDefault && (
                      <button
                        className="btn btn-ghost btn-sm"
                        onClick={() => handleSetDefaultChequeBank(acc)}
                      >
                        Set Cheque Default
                      </button>
                    )}
                    <button
                      className="btn btn-danger btn-sm"
                      onClick={() => handleDeleteBank(acc)}
                    >
                      <Trash2 size={14} />
                    </button>
                  </div>
                </div>
              ))}
              {bankAccounts.length === 0 && (
                <div className="card" style={{ gridColumn: '1 / -1', textAlign: 'center', color: 'var(--text-secondary)' }}>
                  No bank accounts yet. Click &ldquo;Add Bank Account&rdquo; to link your bank management system.
                </div>
              )}
            </div>

            <div className="card">
              <div className="card-header">
                <div className="card-title">Bank Transactions Ledger</div>
              </div>
              <div className="table-wrap">
                <table>
                  <thead>
                    <tr>
                      <th>Date</th>
                      <th>Bank / A/C</th>
                      <th>Source</th>
                      <th>Ref / Cheque #</th>
                      <th>Description</th>
                      <th>Type</th>
                      <th style={{ textAlign: 'right' }}>Amount</th>
                    </tr>
                  </thead>
                  <tbody>
                    {transactions.map((tx) => (
                      <tr key={tx.docId}>
                        <td className="mono">{tx.date}</td>
                        <td>
                          <div style={{ fontWeight: 600 }}>{tx.bankName}</div>
                          <div className="mono" style={{ fontSize: '0.75rem', color: 'var(--text-muted)' }}>
                            {tx.accountNo}
                          </div>
                        </td>
                        <td>
                          <span className="badge badge-deposited">{tx.source || 'Bank'}</span>
                        </td>
                        <td className="mono">{tx.referenceNo}</td>
                        <td>{tx.description}</td>
                        <td>
                          <span
                            className={`badge ${
                              tx.type === 'Credit' ? 'badge-cleared' : 'badge-bounced'
                            }`}
                          >
                            {tx.type}
                          </span>
                        </td>
                        <td
                          className="mono"
                          style={{
                            textAlign: 'right',
                            fontWeight: 700,
                            color: tx.type === 'Credit' ? '#10b981' : '#fda4af'
                          }}
                        >
                          {tx.type === 'Credit' ? '+' : '-'}
                          {fmtMoney(tx.amount, currency)}
                        </td>
                      </tr>
                    ))}
                    {transactions.length === 0 && (
                      <tr>
                        <td colSpan={7} style={{ textAlign: 'center', color: 'var(--text-muted)', padding: 24 }}>
                          No bank transactions recorded yet.
                        </td>
                      </tr>
                    )}
                  </tbody>
                </table>
              </div>
            </div>
          </>
        )}

        {/* SUPPLIERS & BILLS VIEW */}
        {activeTab === 'suppliers' && (
          <div className="card">
            <div className="card-header">
              <div className="card-title">
                <Building2 size={18} color="#6366f1" />
                Suppliers &amp; Cheque Commitments
              </div>
              <button className="btn btn-primary btn-sm" onClick={() => setShowSupplierModal(true)}>
                <Plus size={15} /> Add Supplier
              </button>
            </div>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Supplier Name</th>
                    <th>Contact</th>
                    <th>Cheques Issued</th>
                    <th>Pending Payable</th>
                    <th>Cleared Paid</th>
                  </tr>
                </thead>
                <tbody>
                  {suppliers.map((sup) => {
                    const supCheques = allCheques.filter(
                      (c) =>
                        c.supplierId === sup.docId ||
                        (c.partyName || '').toLowerCase() === (sup.name || '').toLowerCase()
                    );
                    const pendingAmt = supCheques
                      .filter((c) => c.status === 'Pending' || c.status === 'Deposited')
                      .reduce((s, c) => s + (Number(c.amount) || 0), 0);
                    const clearedAmt = supCheques
                      .filter((c) => c.status === 'Cleared')
                      .reduce((s, c) => s + (Number(c.amount) || 0), 0);

                    return (
                      <tr key={sup.docId}>
                        <td>
                          <div style={{ fontWeight: 700 }}>{sup.name}</div>
                          <div style={{ fontSize: '0.76rem', color: 'var(--text-muted)' }}>
                            {sup.address || '—'}
                          </div>
                        </td>
                        <td>
                          <div>{sup.phone || '—'}</div>
                          <div style={{ fontSize: '0.76rem', color: 'var(--text-muted)' }}>
                            {sup.email}
                          </div>
                        </td>
                        <td className="mono">{supCheques.length}</td>
                        <td className="mono" style={{ color: pendingAmt > 0 ? '#f59e0b' : 'var(--text-secondary)' }}>
                          {fmtMoney(pendingAmt, currency)}
                        </td>
                        <td className="mono" style={{ color: '#10b981' }}>
                          {fmtMoney(clearedAmt, currency)}
                        </td>
                      </tr>
                    );
                  })}
                  {suppliers.length === 0 && (
                    <tr>
                      <td colSpan={5} style={{ textAlign: 'center', color: 'var(--text-muted)', padding: 24 }}>
                        No suppliers found. Add a supplier to link with cheque bills.
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>
        )}
      </main>

      {/* Modals */}
      <ChequeModal
        isOpen={showChequeModal}
        onClose={() => setShowChequeModal(false)}
        onSave={handleSaveCheque}
        suppliers={suppliers}
        bankAccounts={bankAccounts}
        isMecposMode={session.mode === 'mecpos'}
      />
      <AddBankModal
        isOpen={showBankModal}
        onClose={() => setShowBankModal(false)}
        onSave={handleAddBank}
      />
      <BankTxModal
        isOpen={showTxModal}
        onClose={() => setShowTxModal(false)}
        onSave={handleBankTx}
        bankAccounts={bankAccounts}
      />
      <SupplierModal
        isOpen={showSupplierModal}
        onClose={() => setShowSupplierModal(false)}
        onSave={handleAddSupplier}
      />

      {/* Toast Notification */}
      {toast && (
        <div
          style={{
            position: 'fixed',
            bottom: 24,
            right: 24,
            background: toast.type === 'error' ? '#9f1239' : '#065f46',
            color: 'white',
            padding: '12px 18px',
            borderRadius: 12,
            fontWeight: 600,
            fontSize: '0.86rem',
            boxShadow: '0 10px 25px rgba(0,0,0,0.4)',
            zIndex: 100
          }}
        >
          {toast.msg}
        </div>
      )}
    </div>
  );
}

function ChequeTable({ cheques, currency, today, statusBadge, onStatusChange, onDelete }) {
  return (
    <div className="table-wrap">
      <table>
        <thead>
          <tr>
            <th>Cheque #</th>
            <th>Cheque Date</th>
            <th>Direction</th>
            <th>Supplier / Party</th>
            <th>Invoice / Bill #</th>
            <th>Bank</th>
            <th style={{ textAlign: 'right' }}>Amount</th>
            <th>Status</th>
            <th style={{ textAlign: 'right' }}>Actions</th>
          </tr>
        </thead>
        <tbody>
          {cheques.map((c) => {
            const isOverdue =
              c.chequeDate &&
              c.chequeDate < today &&
              (c.status === 'Pending' || c.status === 'Deposited');
            const isDueToday =
              c.chequeDate === today &&
              (c.status === 'Pending' || c.status === 'Deposited');

            return (
              <tr key={`${c.sourceCollection || 'chq'}_${c.docId}`}>
                <td>
                  <div className="mono" style={{ fontWeight: 700 }}>
                    #{c.chequeNumber}
                  </div>
                  {c.crossed && (
                    <span style={{ fontSize: '0.7rem', color: 'var(--text-muted)' }}>
                      A/C Payee
                    </span>
                  )}
                </td>
                <td>
                  <div className="mono">{c.chequeDate || '—'}</div>
                  {isOverdue && (
                    <span style={{ fontSize: '0.7rem', color: '#f43f5e', fontWeight: 700 }}>
                      OVERDUE
                    </span>
                  )}
                  {isDueToday && (
                    <span style={{ fontSize: '0.7rem', color: '#f59e0b', fontWeight: 700 }}>
                      DUE TODAY
                    </span>
                  )}
                </td>
                <td>
                  <span
                    className={`badge ${
                      (c.direction || 'Issued') === 'Issued' ? 'badge-issued' : 'badge-received'
                    }`}
                  >
                    {c.direction || 'Issued'}
                  </span>
                </td>
                <td>
                  <div style={{ fontWeight: 600 }}>{c.partyName}</div>
                  {c.notes && (
                    <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)' }}>
                      {c.notes}
                    </div>
                  )}
                </td>
                <td className="mono">{c.invoiceNo || '—'}</td>
                <td>
                  <div>{c.bankName || 'Default Bank'}</div>
                  {c.accountNo && (
                    <div className="mono" style={{ fontSize: '0.74rem', color: 'var(--text-muted)' }}>
                      {c.accountNo}
                    </div>
                  )}
                </td>
                <td className="mono" style={{ textAlign: 'right', fontWeight: 700 }}>
                  {fmtMoney(c.amount, currency)}
                </td>
                <td>{statusBadge(c.status)}</td>
                <td style={{ textAlign: 'right' }}>
                  <div style={{ display: 'inline-flex', gap: 6 }}>
                    {(c.status === 'Pending' || c.status === 'Deposited') && (
                      <>
                        <button
                          className="btn btn-emerald btn-sm"
                          title="Clear Cheque & Update Bank Balance"
                          onClick={() => onStatusChange(c, 'Cleared')}
                        >
                          <CheckCircle2 size={14} /> Clear
                        </button>
                        <button
                          className="btn btn-danger btn-sm"
                          title="Mark Bounced"
                          onClick={() => onStatusChange(c, 'Bounced')}
                        >
                          <Ban size={14} />
                        </button>
                      </>
                    )}
                    {c.status === 'Cleared' && (
                      <button
                        className="btn btn-danger btn-sm"
                        title="Mark Bounced & Reverse Bank"
                        onClick={() => onStatusChange(c, 'Bounced')}
                      >
                        Bounce
                      </button>
                    )}
                    {c.sourceCollection !== 'supplierInvoices' && (
                      <button
                        className="btn btn-ghost btn-sm"
                        title="Delete"
                        onClick={() => onDelete(c)}
                      >
                        <Trash2 size={14} />
                      </button>
                    )}
                  </div>
                </td>
              </tr>
            );
          })}
          {cheques.length === 0 && (
            <tr>
              <td colSpan={9} style={{ textAlign: 'center', color: 'var(--text-muted)', padding: 28 }}>
                No cheques match the current filter.
              </td>
            </tr>
          )}
        </tbody>
      </table>
    </div>
  );
}
