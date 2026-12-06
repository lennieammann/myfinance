/// <reference path="../pb_data/types.d.ts" />

// Etappen 2–4: Budgets, Vorlagen, Rückstellungen, geteilte Ausgaben, Split-Buchungen

const memberRule = '@request.auth.id != "" && household.members.id ?= @request.auth.id';

function autodates() {
  return [
    { name: "created", type: "autodate", onCreate: true, onUpdate: false },
    { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
  ];
}

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  const households = app.findCollectionByNameOrId("households");
  const accounts = app.findCollectionByNameOrId("accounts");
  const categories = app.findCollectionByNameOrId("categories");
  const transactions = app.findCollectionByNameOrId("transactions");

  // Aufteilungsschlüssel im Haushalt, z. B. {"Lennie": 54.5, "Ilenia": 45.5}
  households.fields.add(new JSONField({ name: "shares", maxSize: 2000 }));
  app.save(households);

  // Split-Buchungen und geteilte Ausgaben
  transactions.fields.add(new TextField({ name: "group_id", max: 64 }));
  transactions.fields.add(new SelectField({ name: "share_mode", maxSelect: 1, values: ["income", "half", "settle"] }));
  app.save(transactions);

  // Monatsbudgets pro Kategorie
  app.save(new Collection({
    type: "base",
    name: "budgets",
    listRule: memberRule,
    viewRule: memberRule,
    createRule: memberRule,
    updateRule: memberRule,
    deleteRule: memberRule,
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "category", type: "relation", collectionId: categories.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "amount", type: "number", required: true, onlyInt: true, min: 1 }, // Rappen pro Monat
      { name: "owner_name", type: "text", max: 50 }, // leer = Haushalt
      ...autodates(),
    ],
  }));

  // Vorlagen für häufige Buchungen
  app.save(new Collection({
    type: "base",
    name: "templates",
    listRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    viewRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    createRule: memberRule + ' && created_by = @request.auth.id',
    updateRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    deleteRule: memberRule + ' && (private = false || created_by = @request.auth.id)',
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "name", type: "text", required: true, max: 60 },
      { name: "kind", type: "select", required: true, maxSelect: 1, values: ["expense", "income", "transfer"] },
      { name: "amount", type: "number", onlyInt: true },
      { name: "account", type: "relation", collectionId: accounts.id, maxSelect: 1, cascadeDelete: true },
      { name: "to_account", type: "relation", collectionId: accounts.id, maxSelect: 1, cascadeDelete: true },
      { name: "category", type: "relation", collectionId: categories.id, maxSelect: 1 },
      { name: "payee", type: "text", max: 100 },
      { name: "private", type: "bool" },
      { name: "sort", type: "number", onlyInt: true },
      { name: "created_by", type: "relation", collectionId: users.id, maxSelect: 1, required: true },
      ...autodates(),
    ],
  }));

  // Rückstellungen (Jahresrechnungen und Reserven) mit Soll-Bestand
  app.save(new Collection({
    type: "base",
    name: "reserves",
    listRule: memberRule,
    viewRule: memberRule,
    createRule: memberRule,
    updateRule: memberRule,
    deleteRule: memberRule,
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "name", type: "text", required: true, max: 100 },
      { name: "account", type: "relation", collectionId: accounts.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "category", type: "relation", collectionId: categories.id, maxSelect: 1 },
      { name: "amount_year", type: "number", required: true, onlyInt: true, min: 0 }, // Rappen pro Jahr
      { name: "due_month", type: "number", onlyInt: true, min: 0, max: 12 }, // 0 = ohne Fälligkeit (Reserve)
      { name: "target", type: "number", onlyInt: true, min: 0 }, // Zielbestand für Reserven
      { name: "active", type: "bool" },
      { name: "sort", type: "number", onlyInt: true },
      ...autodates(),
    ],
  }));
}, (app) => {
  for (const name of ["reserves", "templates", "budgets"]) {
    try { app.delete(app.findCollectionByNameOrId(name)); } catch (_) {}
  }
  const tx = app.findCollectionByNameOrId("transactions");
  tx.fields.removeByName("group_id");
  tx.fields.removeByName("share_mode");
  app.save(tx);
  const hh = app.findCollectionByNameOrId("households");
  hh.fields.removeByName("shares");
  app.save(hh);
});
