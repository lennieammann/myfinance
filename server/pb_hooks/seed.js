// Startdaten aus «Master_Budget_Vermoegen_Final.xlsx» (ohne IBAN und Kontonummern).
// owner: "self" = die Person, die den Haushalt anlegt; "partner" = Ilenia; "shared" = gemeinsam.

module.exports = {
  categories: [
    { code: "1", name: "Einnahmen", kind: "income", children: [
      ["1.1", "Nettolohn", "fixed"],
      ["1.2", "Lohnzulagen / Spesen", "variable"],
      ["1.3", "Bonus", "variable"],
      ["1.4", "Nebenverdienste (Feuerwehr, De-Icing, Dividenden)", "variable"],
    ]},
    { code: "2", name: "Wohnen", kind: "expense", children: [
      ["2.1", "Miete", "fixed"],
      ["2.2", "Nebenkosten", "fixed"],
      ["2.3", "Haushaltsstrom", "fixed"],
      ["2.4", "Serafe", "fixed"],
      ["2.5", "Parkplatz", "fixed"],
      ["2.8", "Haushaltsgeräte", "variable"],
      ["2.9", "Einrichtung", "variable"],
      ["2.10", "NK-Nachzahlung", "variable"],
    ]},
    { code: "3", name: "Versicherungen", kind: "expense", children: [
      ["3.1", "Krankenkasse Grundversicherung", "fixed"],
      ["3.2", "Krankenkasse Zusatzversicherung", "fixed"],
      ["3.4", "Hausrat & Privathaftpflicht", "fixed"],
    ]},
    { code: "4", name: "Steuern & Abgaben", kind: "expense", children: [
      ["4.1", "Einkommenssteuern", "fixed"],
      ["4.3", "Feuerwehrersatzabgabe", "fixed"],
    ]},
    { code: "5", name: "Mobilität", kind: "expense", children: [
      ["5.1", "Autoversicherung", "fixed"],
      ["5.2", "Verkehrssteuer", "fixed"],
      ["5.3", "Autobahnvignette", "fixed"],
      ["5.4", "Treibstoff Arbeitsweg", "variable"],
      ["5.5", "Treibstoff Freizeit", "variable"],
      ["5.6", "Service / Reparaturen", "variable"],
      ["5.7", "Parkgebühren / Autowäsche", "variable"],
      ["5.12", "MFK / Strassenverkehrsamt", "fixed"],
    ]},
    { code: "6", name: "Kommunikation & Abos", kind: "expense", children: [
      ["6.1", "Internet & TV", "fixed"],
      ["6.2", "Handy-Abo", "fixed"],
      ["6.3", "Streaming", "fixed"],
      ["6.4", "Cloud & Software", "fixed"],
    ]},
    { code: "7", name: "Haushalt & Grundbedarf", kind: "expense", children: [
      ["7.1", "Lebensmittel", "variable"],
      ["7.2", "Körperpflege", "variable"],
      ["7.3", "Haushalt & Reinigung", "variable"],
    ]},
    { code: "8", name: "Gesundheit", kind: "expense", children: [
      ["8.1", "Zahnarzt & Dentalhygiene", "variable"],
      ["8.2", "Optiker", "variable"],
      ["8.3", "Medikamente & Apotheke", "variable"],
    ]},
    { code: "9", name: "Lifestyle & Freizeit", kind: "expense", children: [
      ["9.1", "Verpflegung Arbeit", "variable"],
      ["9.2", "Restaurants & Take-away", "variable"],
      ["9.3", "Coiffeur", "variable"],
      ["9.4", "Kleider & Schuhe", "variable"],
      ["9.5", "Sport & Hobbys", "variable"],
    ]},
    { code: "10", name: "Sicherheit & Wünsche", kind: "saving", children: [
      ["10.1", "Ferien & Reisen", "variable"],
      ["10.7", "Notgroschen", "fixed"],
    ]},
    { code: "11", name: "Vorsorge & Investieren", kind: "saving", children: [
      ["11.1", "Säule 3a", "fixed"],
      ["11.2", "ETF-Sparplan", "fixed"],
      ["11.3", "Krypto", "fixed"],
    ]},
  ],

  accounts: [
    // Gemeinsam
    { name: "Gemeinschaftskonto", type: "giro", bank: "ZKB", owner: "shared", purpose: "Miete, Nebenkosten, Serafe, Parkplatz, Hausrat, Internet" },
    // Lennie
    { name: "Hauptkonto (Lohnkonto)", type: "giro", bank: "ZKB", owner: "self", purpose: "Lohneingang, alle Daueraufträge gehen von hier ab" },
    { name: "Konsumkonto", type: "giro", bank: "ZKB", owner: "self", purpose: "Variable Alltagsausgaben" },
    { name: "Wunschkonto", type: "savings", bank: "ZKB", owner: "self", purpose: "Ferien & Reisen" },
    { name: "Sparkonto", type: "savings", bank: "ZKB", owner: "self", purpose: "Notgroschen / Liquiditätsreserve" },
    { name: "RS Rechnungen", type: "savings", bank: "ZKB", owner: "self", purpose: "Periodische Jahresrechnungen" },
    { name: "RS Reserve", type: "savings", bank: "ZKB", owner: "self", purpose: "Unregelmässige Kosten (Zahnarzt, Service …)" },
    { name: "Cembra mySavings Plus (Steuern)", type: "savings", bank: "Cembra", owner: "self", purpose: "Steuerkonto" },
    { name: "Cembra mySavings", type: "savings", bank: "Cembra", owner: "self", purpose: "Reserve, aktuell inaktiv" },
    { name: "Cembra Certo (Kreditkarte)", type: "credit_card", bank: "Cembra", owner: "self", purpose: "Lebensmittel-Einkäufe" },
    { name: "Säule 3a", type: "pillar3a", bank: "Finpension", owner: "self", purpose: "Altersvorsorge" },
    { name: "Finpension Invest", type: "depot", bank: "Finpension", owner: "self", purpose: "Freies Anlagedepot" },
    { name: "Interactive Brokers", type: "depot", bank: "Interactive Brokers", owner: "self", purpose: "ETF-Sparplan", currency: "USD" },
    // Ilenia
    { name: "Hauptkonto (Lohnkonto)", type: "giro", bank: "ZKB", owner: "partner", purpose: "Lohneingang" },
    { name: "Konsumkonto", type: "giro", bank: "ZKB", owner: "partner", purpose: "Variable Alltagsausgaben" },
    { name: "Wunschkonto", type: "savings", bank: "ZKB", owner: "partner", purpose: "Ferien & Reisen" },
    { name: "Sparkonto", type: "savings", bank: "ZKB", owner: "partner", purpose: "Liquiditätsreserve" },
    { name: "Steuerkonto", type: "savings", bank: "ZKB", owner: "partner", purpose: "Steuern + Feuerwehrersatzabgabe" },
    { name: "RS Rechnungen", type: "savings", bank: "ZKB", owner: "partner", purpose: "Periodische Jahresrechnungen" },
    { name: "RS Reserve", type: "savings", bank: "ZKB", owner: "partner", purpose: "Unregelmässige Kosten" },
    { name: "Cembra Kreditkarte", type: "credit_card", bank: "Cembra", owner: "partner", purpose: "Lebensmittel" },
    { name: "Säule 3a", type: "pillar3a", bank: "Finpension", owner: "partner", purpose: "Altersvorsorge" },
    { name: "Interactive Brokers", type: "depot", bank: "Interactive Brokers", owner: "partner", purpose: "ETF-Sparplan", currency: "USD" },
    { name: "Kraken", type: "crypto", bank: "Kraken", owner: "partner", purpose: "Krypto" },
  ],
};
