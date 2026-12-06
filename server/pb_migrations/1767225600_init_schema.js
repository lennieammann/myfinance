/// <reference path="../pb_data/types.d.ts" />

// myFinance – Grund-Datenmodell (Etappe 1)
// Beträge werden immer als ganze Rappen gespeichert (CHF 12.50 = 1250).

const memberRule = '@request.auth.id != "" && household.members.id ?= @request.auth.id';

function autodates() {
  return [
    { name: "created", type: "autodate", onCreate: true, onUpdate: false },
    { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
  ];
}

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");

  // ---------- Haushalt ----------
  const households = new Collection({
    type: "base",
    name: "households",
    listRule: '@request.auth.id != "" && members.id ?= @request.auth.id',
    viewRule: '@request.auth.id != "" && members.id ?= @request.auth.id',
    createRule: null, // nur über /api/myfinance/setup
    updateRule: '@request.auth.id != "" && members.id ?= @request.auth.id',
    deleteRule: null,
    fields: [
      { name: "name", type: "text", required: true, max: 100 },
      { name: "members", type: "relation", collectionId: users.id, maxSelect: 10, required: true },
      { name: "base_currency", type: "text", max: 3 },
      ...autodates(),
    ],
  });
  app.save(households);

  // ---------- Konten ----------
  const accounts = new Collection({
    type: "base",
    name: "accounts",
    listRule: memberRule + ' && (private = false || owner = @request.auth.id)',
    viewRule: memberRule + ' && (private = false || owner = @request.auth.id)',
    createRule: memberRule,
    updateRule: memberRule + ' && (private = false || owner = @request.auth.id)',
    deleteRule: memberRule + ' && (private = false || owner = @request.auth.id)',
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "name", type: "text", required: true, max: 100 },
      {
        name: "type", type: "select", required: true, maxSelect: 1,
        values: ["giro", "savings", "credit_card", "cash", "pillar3a", "depot", "crypto", "loan", "other"],
      },
      { name: "purpose", type: "text", max: 300 },
      { name: "bank", type: "text", max: 100 },
      { name: "owner", type: "relation", collectionId: users.id, maxSelect: 1 },
      { name: "owner_name", type: "text", max: 50 }, // Anzeige: Lennie, Ilenia, Gemeinsam
      { name: "currency", type: "text", required: true, max: 3 },
      { name: "opening_balance", type: "number", onlyInt: true }, // Rappen
      { name: "opening_date", type: "date" },
      { name: "private", type: "bool" },
      { name: "archived", type: "bool" },
      { name: "sort", type: "number", onlyInt: true },
      { name: "color", type: "text", max: 20 },
      { name: "icon", type: "text", max: 50 },
      ...autodates(),
    ],
    indexes: ["CREATE INDEX idx_accounts_household ON accounts (household)"],
  });
  app.save(accounts);

  // ---------- Kategorien ----------
  const categories = new Collection({
    type: "base",
    name: "categories",
    listRule: memberRule,
    viewRule: memberRule,
    createRule: memberRule,
    updateRule: memberRule,
    deleteRule: memberRule,
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "code", type: "text", max: 10 }, // z. B. "5.4" wie in der Master-Datei
      { name: "name", type: "text", required: true, max: 100 },
      { name: "kind", type: "select", required: true, maxSelect: 1, values: ["expense", "income", "saving"] },
      { name: "cost_type", type: "select", maxSelect: 1, values: ["fixed", "variable"] },
      { name: "icon", type: "text", max: 50 },
      { name: "color", type: "text", max: 20 },
      { name: "sort", type: "number", onlyInt: true },
      { name: "archived", type: "bool" },
      ...autodates(),
    ],
    indexes: ["CREATE INDEX idx_categories_household ON categories (household)"],
  });
  app.save(categories);
  // Unterkategorien: Verweis auf die Oberkategorie (gleiche Tabelle)
  categories.fields.add(new RelationField({ name: "parent", collectionId: categories.id, maxSelect: 1 }));
  app.save(categories);

  // ---------- Daueraufträge / wiederkehrende Buchungen ----------
  const recurring = new Collection({
    type: "base",
    name: "recurring",
    listRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    viewRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    createRule: memberRule + ' && created_by = @request.auth.id',
    updateRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    deleteRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "name", type: "text", required: true, max: 100 },
      { name: "kind", type: "select", required: true, maxSelect: 1, values: ["expense", "income", "transfer"] },
      { name: "amount", type: "number", required: true, onlyInt: true, min: 1 }, // Rappen
      { name: "account", type: "relation", collectionId: accounts.id, maxSelect: 1, required: true },
      { name: "to_account", type: "relation", collectionId: accounts.id, maxSelect: 1 },
      { name: "category", type: "relation", collectionId: categories.id, maxSelect: 1 },
      { name: "payee", type: "text", max: 100 },
      { name: "note", type: "text", max: 500 },
      { name: "interval", type: "select", required: true, maxSelect: 1, values: ["monthly", "quarterly", "yearly"] },
      { name: "next_date", type: "date", required: true },
      { name: "end_date", type: "date" },
      { name: "payment_method", type: "select", maxSelect: 1, values: ["DA", "eBill", "LSV", "RS", "Konsum", "GK", "Steuer", "Karte", "TWINT", "Bar"] },
      { name: "active", type: "bool" },
      { name: "private", type: "bool" },
      { name: "created_by", type: "relation", collectionId: users.id, maxSelect: 1, required: true },
      ...autodates(),
    ],
  });
  app.save(recurring);

  // ---------- Buchungen ----------
  const transactions = new Collection({
    type: "base",
    name: "transactions",
    listRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    viewRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    createRule: memberRule + ' && created_by = @request.auth.id',
    updateRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    deleteRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "kind", type: "select", required: true, maxSelect: 1, values: ["expense", "income", "transfer"] },
      { name: "date", type: "date", required: true },
      { name: "amount", type: "number", required: true, onlyInt: true, min: 1 }, // Rappen, immer positiv
      { name: "currency", type: "text", max: 3 }, // Originalwährung, falls nicht CHF
      { name: "original_amount", type: "number", onlyInt: true },
      { name: "account", type: "relation", collectionId: accounts.id, maxSelect: 1, required: true },
      { name: "to_account", type: "relation", collectionId: accounts.id, maxSelect: 1 },
      { name: "category", type: "relation", collectionId: categories.id, maxSelect: 1 },
      { name: "payee", type: "text", max: 100 },
      { name: "note", type: "text", max: 1000 },
      { name: "tags", type: "json", maxSize: 2000 },
      { name: "payment_method", type: "select", maxSelect: 1, values: ["DA", "eBill", "LSV", "RS", "Konsum", "GK", "Steuer", "Karte", "TWINT", "Bar"] },
      { name: "receipt", type: "file", maxSelect: 1, maxSize: 10485760, mimeTypes: ["image/jpeg", "image/png", "image/heic", "application/pdf"] },
      { name: "recurring", type: "relation", collectionId: recurring.id, maxSelect: 1 },
      { name: "private", type: "bool" },
      { name: "client_id", type: "text", max: 64 }, // für Offline-Sync (Duplikate verhindern)
      { name: "created_by", type: "relation", collectionId: users.id, maxSelect: 1, required: true },
      ...autodates(),
    ],
    indexes: [
      "CREATE INDEX idx_tx_household_date ON transactions (household, date)",
      "CREATE INDEX idx_tx_account ON transactions (account)",
      "CREATE UNIQUE INDEX idx_tx_client_id ON transactions (client_id) WHERE client_id != ''",
    ],
  });
  app.save(transactions);
}, (app) => {
  for (const name of ["transactions", "recurring", "categories", "accounts", "households"]) {
    try { app.delete(app.findCollectionByNameOrId(name)); } catch (_) {}
  }
});
