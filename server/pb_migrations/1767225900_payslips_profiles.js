/// <reference path="../pb_data/types.d.ts" />

// Lohnabrechnungen, Lohnabzüge, 13. Monatslohn, Einkommensprofile

const memberRule = '@request.auth.id != "" && household.members.id ?= @request.auth.id';

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  const households = app.findCollectionByNameOrId("households");
  const categories = app.findCollectionByNameOrId("categories");

  // Neue Kategorienart «deduction» (Lohnabzüge)
  const kind = categories.fields.getByName("kind");
  kind.values = ["expense", "income", "saving", "deduction"];
  app.save(categories);

  // Einkommensprofile, gelernte Zuordnungen, Basis der Aufteilung
  households.fields.add(new JSONField({ name: "profiles", maxSize: 5000 }));
  households.fields.add(new JSONField({ name: "payslip_rules", maxSize: 20000 }));
  households.fields.add(new TextField({ name: "share_basis", max: 20 })); // "manual" oder "annual"
  app.save(households);

  // Lohnabrechnungen (PDF geschützt, nur für die Person sichtbar, die sie hochgeladen hat)
  const ownRule = memberRule + " && created_by = @request.auth.id";
  app.save(new Collection({
    type: "base",
    name: "payslips",
    listRule: ownRule,
    viewRule: ownRule,
    createRule: ownRule,
    updateRule: ownRule,
    deleteRule: ownRule,
    fields: [
      { name: "household", type: "relation", collectionId: households.id, maxSelect: 1, required: true, cascadeDelete: true },
      { name: "file", type: "file", maxSelect: 1, maxSize: 5242880, mimeTypes: ["application/pdf"], protected: true, required: true },
      { name: "period", type: "text", max: 7 },
      { name: "parsed", type: "json", maxSize: 50000 },
      { name: "group_id", type: "text", max: 64 },
      { name: "created_by", type: "relation", collectionId: users.id, maxSelect: 1, required: true },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
  }));

  // Bestehende Haushalte ergänzen: neue Kategorien und Standard-Profile
  for (const hh of app.findAllRecords("households")) {
    const existing = app.findRecordsByFilter("categories", "household = {:hh}", "sort", 0, 0, { hh: hh.id });
    const byCode = {};
    let maxSort = 0;
    for (const c of existing) {
      byCode[c.getString("code")] = c;
      maxSort = Math.max(maxSort, c.getInt("sort"));
    }
    function add(code, name, kindValue, parentId, costType) {
      if (byCode[code]) return byCode[code];
      const r = new Record(categories);
      r.set("household", hh.id);
      r.set("code", code);
      r.set("name", name);
      r.set("kind", kindValue);
      if (parentId) r.set("parent", parentId);
      if (costType) r.set("cost_type", costType);
      r.set("sort", ++maxSort);
      app.save(r);
      byCode[code] = r;
      return r;
    }
    if (byCode["1"]) add("1.5", "13. Monatslohn", "income", byCode["1"].id, "fixed");
    const ded = add("12", "Lohnabzüge", "deduction", "", "");
    add("12.1", "Sozialversicherungen (AHV, ALV, NBU, KTG)", "deduction", ded.id, "fixed");
    add("12.2", "Pensionskasse", "deduction", ded.id, "fixed");
    add("12.3", "Übrige Lohnabzüge", "deduction", ded.id, "fixed");

    let current = {};
    try { current = JSON.parse(hh.getString("profiles") || "{}") || {}; } catch (_) {}
    if (Object.keys(current).length === 0) {
      const profiles = {};
      let shares = {};
      try { shares = JSON.parse(hh.getString("shares") || "{}") || {}; } catch (_) {}
      for (const name of Object.keys(shares)) profiles[name] = { net: 0, count: 12, month13: 12 };
      // Werte aus der Master-Datei
      if (profiles["Lennie"]) profiles["Lennie"] = { net: 600000, count: 12, month13: 12 };
      if (profiles["Ilenia"]) profiles["Ilenia"] = { net: 500720, count: 13, month13: 12 };
      hh.set("profiles", profiles);
      hh.set("share_basis", "manual");
      app.save(hh);
    }
  }
}, (app) => {
  try { app.delete(app.findCollectionByNameOrId("payslips")); } catch (_) {}
  const hh = app.findCollectionByNameOrId("households");
  for (const f of ["profiles", "payslip_rules", "share_basis"]) hh.fields.removeByName(f);
  app.save(hh);
});
