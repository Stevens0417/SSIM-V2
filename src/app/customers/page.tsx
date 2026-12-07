"use client";

import { useState, useEffect, useMemo, useCallback, useRef } from "react";
import { useAuth } from "@/components/auth/AuthProvider";
import { REQUIRED_CUSTOMER_FIELDS, validateCustomer, type CustomerFieldErrors } from "@/lib/customer-input";
import {
  fetchCustomers,
  insertCustomer,
  updateCustomer,
  deleteCustomer,
  type CustomerOption,
} from "@/services/customer.service";
import styles from "./customers.module.css";

type FormMode = "add" | "edit" | null;

interface FormState {
  customer_name: string;
  farm_name: string;
  phone_number: string;
  address: string;
  city: string;
  province: string;
  postal_code: string;
  tsa_number: string;
}

const emptyForm = (): FormState => ({
  customer_name: "",
  farm_name: "",
  phone_number: "",
  address: "",
  city: "",
  province: "",
  postal_code: "",
  tsa_number: "",
});

export default function CustomersPage() {
  const { user, loading } = useAuth();
  if (loading || !user) return null;
  return <AccountCustomers key={user.id} />;
}

const FORM_FIELDS: { key: keyof FormState; label: string }[] = [
  { key: "customer_name", label: "Customer Name" },
  { key: "farm_name", label: "Farm Name" },
  { key: "tsa_number", label: "TSA Number" },
  { key: "phone_number", label: "Phone" },
  { key: "address", label: "Address" },
  { key: "city", label: "City" },
  { key: "province", label: "Province" },
  { key: "postal_code", label: "Postal Code" },
];

function AccountCustomers() {
  const active = useRef(false);
  const loadSequence = useRef(0);
  const [customers, setCustomers] = useState<CustomerOption[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);

  const [searchTerm, setSearchTerm] = useState("");
  const [formMode, setFormMode] = useState<FormMode>(null);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [form, setForm] = useState<FormState>(emptyForm());
  const [fieldErrors, setFieldErrors] = useState<CustomerFieldErrors>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const loadCustomers = useCallback(async () => {
    const sequence = ++loadSequence.current;
    const current = () => active.current && sequence === loadSequence.current;
    setLoading(true);
    setLoadError(null);
    try {
      const data = await fetchCustomers();
      if (current()) setCustomers(data);
    } catch (err) {
      if (current()) setLoadError(err instanceof Error ? err.message : "Failed to load customers");
    } finally {
      if (current()) setLoading(false);
    }
  }, []);

  useEffect(() => {
    active.current = true;
    void loadCustomers();
    return () => { active.current = false; };
  }, [loadCustomers]);

  const filtered = useMemo(() => {
    if (!searchTerm.trim()) return customers;
    const term = searchTerm.toLowerCase();
    return customers.filter(
      (c) =>
        c.customer_name.toLowerCase().includes(term) ||
        (c.farm_name ?? "").toLowerCase().includes(term) ||
        (c.city ?? "").toLowerCase().includes(term) ||
        (c.tsa_number ?? "").toLowerCase().includes(term)
    );
  }, [customers, searchTerm]);

  const openAdd = () => {
    setForm(emptyForm());
    setFieldErrors({});
    setFormError(null);
    setEditingId(null);
    setFormMode("add");
    setSuccessMsg(null);
  };

  const openEdit = (customer: CustomerOption) => {
    setForm({
      customer_name: customer.customer_name,
      farm_name: customer.farm_name ?? "",
      phone_number: customer.phone_number ?? "",
      address: customer.address ?? "",
      city: customer.city ?? "",
      province: customer.province ?? "",
      postal_code: customer.postal_code ?? "",
      tsa_number: customer.tsa_number ?? "",
    });
    setFieldErrors({});
    setFormError(null);
    setEditingId(customer.id);
    setFormMode("edit");
    setSuccessMsg(null);
  };

  const cancelForm = () => {
    setFormMode(null);
    setEditingId(null);
    setForm(emptyForm());
    setFieldErrors({});
    setFormError(null);
  };

  const handleSave = async () => {
    if (isSaving) return;

    setFormError(null);
    const errors = validateCustomer(form);
    setFieldErrors(errors);
    if (Object.keys(errors).length) return;

    setIsSaving(true);
    try {
      if (formMode === "add") {
        await insertCustomer(form);
        if (!active.current) return;
        setSuccessMsg(`Customer "${form.customer_name.trim()}" added.`);
      } else if (formMode === "edit" && editingId) {
        await updateCustomer(editingId, form);
        if (!active.current) return;
        setSuccessMsg(`Customer "${form.customer_name.trim()}" updated.`);
      }
      cancelForm();
      await loadCustomers();
    } catch (err) {
      if (!active.current) return;
      const msg = err instanceof Error ? err.message : "Failed to save customer";
      if (msg.toLowerCase().includes("already exists")) {
        setFieldErrors({ customer_name: msg });
      } else {
        setFormError(msg);
      }
    } finally {
      if (active.current) setIsSaving(false);
    }
  };

  const handleDelete = async (customer: CustomerOption) => {
    if (
      !window.confirm(
        `Delete "${customer.customer_name}"? This cannot be undone.`
      )
    ) {
      return;
    }
    setSuccessMsg(null);
    try {
      await deleteCustomer(customer.id);
      if (!active.current) return;
      setSuccessMsg(`Customer "${customer.customer_name}" deleted.`);
      setCustomers((prev) => prev.filter((c) => c.id !== customer.id));
    } catch (err) {
      if (active.current) setLoadError(err instanceof Error ? err.message : "Failed to delete customer");
    }
  };

  const handleFieldChange = (field: keyof FormState, value: string) => {
    setForm((prev) => ({ ...prev, [field]: value }));
    setFieldErrors((prev) => ({ ...prev, [field]: undefined }));
    setFormError(null);
  };

  return (
    <div>
      <h1 className={styles.heading}>Customers</h1>

      {loadError && <div className={styles.error}>{loadError}</div>}
      {successMsg && <div className={styles.success}>{successMsg}</div>}

      {/* ---- Add / Edit Form ---- */}
      {formMode && (
        <div className={styles.formPanel}>
          <div className={styles.formTitle}>
            {formMode === "add" ? "Add Customer" : "Edit Customer"}
          </div>
          {formError && <div className={styles.error}>{formError}</div>}
          <div className={styles.formGrid}>
            {FORM_FIELDS.map(({ key, label }) => {
              const required = key in REQUIRED_CUSTOMER_FIELDS;
              const error = fieldErrors[key];
              return (
                <div key={key} className={key === "customer_name" ? styles.fieldFull : styles.field}>
                  <label className={styles.label} htmlFor={`customer-${key}`}>{label}{required ? " *" : ""}</label>
                  <input
                    id={`customer-${key}`}
                    className={`${styles.input} ${error ? styles.inputError : ""}`}
                    type="text"
                    value={form[key]}
                    onChange={(e) => handleFieldChange(key, e.target.value)}
                    placeholder={required ? label : "Optional"}
                    required={required}
                    aria-invalid={!!error}
                    aria-describedby={error ? `customer-${key}-error` : undefined}
                    autoFocus={key === "customer_name"}
                  />
                  {error && <span id={`customer-${key}-error`} className={styles.fieldErrorText}>{error}</span>}
                </div>
              );
            })}
          </div>
          <div className={styles.formActions}>
            <button
              className={styles.saveBtn}
              onClick={handleSave}
              disabled={isSaving}
            >
              {isSaving ? "Saving…" : formMode === "add" ? "Add Customer" : "Save Changes"}
            </button>
            <button className={styles.cancelBtn} onClick={cancelForm} disabled={isSaving}>
              Cancel
            </button>
          </div>
        </div>
      )}

      {/* ---- Toolbar ---- */}
      <div className={styles.toolbar}>
        <input
          className={styles.searchInput}
          type="text"
          placeholder="Search customers…"
          value={searchTerm}
          onChange={(e) => setSearchTerm(e.target.value)}
        />
        {!formMode && (
          <button className={styles.addBtn} onClick={openAdd}>
            + Add Customer
          </button>
        )}
      </div>

      {/* ---- Table ---- */}
      {loading ? (
        <div className={styles.status}>Loading customers…</div>
      ) : customers.length === 0 ? (
        <div className={styles.status}>No customers yet. Add your first customer above.</div>
      ) : filtered.length === 0 ? (
        <div className={styles.status}>No customers match your search.</div>
      ) : (
        <div className={styles.wrapper}>
          <table className={styles.table}>
            <thead>
              <tr>
                <th>Name</th>
                <th>Farm</th>
                <th>TSA #</th>
                <th>Phone</th>
                <th>City</th>
                <th>Province</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {filtered.map((c) => (
                <tr key={c.id}>
                  <td>{c.customer_name}</td>
                  <td>{c.farm_name || "—"}</td>
                  <td>{c.tsa_number || "—"}</td>
                  <td>{c.phone_number || "—"}</td>
                  <td>{c.city || "—"}</td>
                  <td>{c.province || "—"}</td>
                  <td className={styles.actionCell}>
                    <button
                      className={styles.editBtn}
                      onClick={() => openEdit(c)}
                    >
                      Edit
                    </button>
                    <button
                      className={styles.deleteBtn}
                      onClick={() => handleDelete(c)}
                    >
                      Delete
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
