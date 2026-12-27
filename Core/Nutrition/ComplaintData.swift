// AUTOMATISCH ERZEUGT aus web/js/beschwerden-daten.js – nicht von Hand ändern.
// Neu erzeugen: node Tools/beschwerden.mjs

enum ComplaintData {
    static let json = #"""
{
 "complaints": [
  {
   "key": "bauch",
   "label": "Bauchschmerzen",
   "hours": 24,
   "typical": [
    "milk",
    "gluten",
    "onion",
    "legumes",
    "cabbage",
    "fructose",
    "sweetener",
    "spicy",
    "fatty",
    "caffeine",
    "big"
   ],
   "warn": "bauch"
  },
  {
   "key": "blaehung",
   "label": "Blähbauch",
   "hours": 24,
   "typical": [
    "milk",
    "onion",
    "legumes",
    "cabbage",
    "fructose",
    "sweetener",
    "gluten",
    "fizzy"
   ]
  },
  {
   "key": "durchfall",
   "label": "Durchfall",
   "hours": 24,
   "typical": [
    "milk",
    "fructose",
    "sweetener",
    "caffeine",
    "alcohol",
    "spicy",
    "fatty"
   ],
   "warn": "durchfall"
  },
  {
   "key": "verstopfung",
   "label": "Verstopfung",
   "hours": 48,
   "typical": []
  },
  {
   "key": "uebelkeit",
   "label": "Übelkeit",
   "hours": 24,
   "typical": [
    "fatty",
    "alcohol",
    "milk",
    "caffeine",
    "big"
   ],
   "warn": "bauch"
  },
  {
   "key": "sodbrennen",
   "label": "Sodbrennen",
   "hours": 6,
   "typical": [
    "fatty",
    "spicy",
    "tomato",
    "citrus",
    "chocolate",
    "caffeine",
    "alcohol",
    "fizzy",
    "onion",
    "late",
    "big"
   ]
  },
  {
   "key": "brust",
   "label": "Brustschmerzen",
   "hours": 6,
   "typical": [
    "fatty",
    "spicy",
    "tomato",
    "citrus",
    "caffeine",
    "alcohol",
    "late",
    "big"
   ],
   "warn": "brust"
  },
  {
   "key": "kopf",
   "label": "Kopfschmerzen",
   "hours": 24,
   "typical": [
    "alcohol",
    "caffeine",
    "aged",
    "processed",
    "chocolate",
    "sweetener"
   ],
   "warn": "kopf"
  },
  {
   "key": "migraene",
   "label": "Migräne",
   "hours": 24,
   "typical": [
    "alcohol",
    "caffeine",
    "aged",
    "processed",
    "chocolate",
    "sweetener"
   ],
   "warn": "kopf"
  },
  {
   "key": "schwindel",
   "label": "Schwindel",
   "hours": 12,
   "typical": [
    "alcohol",
    "caffeine"
   ],
   "warn": "schwindel"
  },
  {
   "key": "herzrasen",
   "label": "Herzrasen",
   "hours": 6,
   "typical": [
    "caffeine",
    "alcohol",
    "aged",
    "big"
   ],
   "warn": "herzrasen"
  },
  {
   "key": "muede",
   "label": "Müde und schlapp",
   "hours": 12,
   "typical": [
    "big",
    "sugar",
    "alcohol"
   ]
  },
  {
   "key": "konzentration",
   "label": "Kopf wie im Nebel",
   "hours": 24,
   "typical": [
    "alcohol",
    "sugar",
    "big"
   ]
  },
  {
   "key": "stimmung",
   "label": "Gereizt, schlecht drauf",
   "hours": 24,
   "typical": [
    "alcohol",
    "caffeine",
    "sugar"
   ]
  },
  {
   "key": "schlaf",
   "label": "Schlecht geschlafen",
   "hours": 12,
   "typical": [
    "caffeine",
    "alcohol",
    "late",
    "big",
    "spicy"
   ]
  },
  {
   "key": "haut",
   "label": "Juckreiz, Ausschlag",
   "hours": 48,
   "typical": [
    "aged",
    "nuts",
    "peanut",
    "milk",
    "egg",
    "fish",
    "shellfish",
    "soy",
    "alcohol"
   ],
   "warn": "allergie"
  },
  {
   "key": "pickel",
   "label": "Pickel",
   "hours": 48,
   "typical": [
    "milk",
    "sugar"
   ]
  },
  {
   "key": "mund",
   "label": "Kribbeln oder Schwellung im Mund",
   "hours": 3,
   "typical": [
    "nuts",
    "peanut",
    "fructose",
    "fish",
    "shellfish",
    "egg",
    "milk",
    "soy"
   ],
   "warn": "allergie"
  },
  {
   "key": "schnupfen",
   "label": "Laufende, verstopfte Nase",
   "hours": 12,
   "typical": [
    "aged",
    "alcohol"
   ]
  },
  {
   "key": "gelenke",
   "label": "Gelenkschmerzen",
   "hours": 48,
   "typical": [
    "alcohol",
    "redmeat",
    "shellfish"
   ],
   "warn": "gelenke"
  }
 ],
 "good": [
  {
   "key": "gut",
   "label": "Guter Tag",
   "hours": 24,
   "minute": 1200,
   "typical": [
    "alcohol",
    "sugar",
    "big",
    "late"
   ]
  },
  {
   "key": "gutschlaf",
   "label": "Gut geschlafen",
   "hours": 14,
   "minute": 480,
   "typical": [
    "caffeine",
    "alcohol",
    "late",
    "big",
    "spicy"
   ]
  },
  {
   "key": "energie",
   "label": "Viel Energie",
   "hours": 24,
   "minute": 1200,
   "typical": [
    "alcohol",
    "sugar",
    "big",
    "late"
   ]
  },
  {
   "key": "klar",
   "label": "Klarer Kopf",
   "hours": 24,
   "minute": 1200,
   "typical": [
    "alcohol",
    "sugar",
    "big"
   ]
  },
  {
   "key": "bauchgut",
   "label": "Bauch war ruhig",
   "hours": 24,
   "minute": 1200,
   "typical": [
    "milk",
    "gluten",
    "onion",
    "legumes",
    "cabbage",
    "fructose",
    "sweetener",
    "spicy",
    "fatty",
    "big"
   ]
  }
 ],
 "goodReasons": [
  {
   "key": "ausgeschlafen",
   "label": "Gut geschlafen"
  },
  {
   "key": "bewegt",
   "label": "Viel bewegt"
  },
  {
   "key": "draussen",
   "label": "Draußen gewesen"
  },
  {
   "key": "ruhe",
   "label": "Wenig Stress"
  },
  {
   "key": "menschen",
   "label": "Schöne Zeit mit anderen"
  },
  {
   "key": "leicht",
   "label": "Leicht gegessen"
  },
  {
   "key": "wasser",
   "label": "Genug getrunken"
  },
  {
   "key": "frei",
   "label": "Frei gehabt"
  }
 ],
 "customHours": 24,
 "levels": [
  {
   "value": 1,
   "label": "leicht"
  },
  {
   "value": 2,
   "label": "mittel"
  },
  {
   "value": 3,
   "label": "stark"
  }
 ],
 "circumstances": [
  {
   "key": "stress",
   "label": "Stress"
  },
  {
   "key": "schlaf",
   "label": "Schlecht geschlafen"
  },
  {
   "key": "trinken",
   "label": "Wenig getrunken"
  },
  {
   "key": "krank",
   "label": "Erkältet oder krank"
  },
  {
   "key": "medikament",
   "label": "Medikament genommen"
  },
  {
   "key": "sport",
   "label": "Hart trainiert"
  },
  {
   "key": "ausgelassen",
   "label": "Mahlzeit ausgelassen"
  },
  {
   "key": "zyklus",
   "label": "Periode"
  }
 ],
 "warnings": {
  "brust": {
   "emergency": true,
   "title": "Brustschmerzen zuerst ernst nehmen",
   "text": "Sofort 112 rufen, wenn es drückt oder eng ist, in Arm, Rücken, Kiefer oder Oberbauch zieht, oder wenn Atemnot, kalter Schweiß, Übelkeit oder Schwindel dazukommen. Nicht abwarten und nicht erst nach dem Essen suchen. Auch ohne diese Zeichen: Brustschmerzen ärztlich abklären lassen."
  },
  "allergie": {
   "emergency": true,
   "title": "Kann eine Allergie sein",
   "text": "Sofort 112 rufen bei Atemnot, Schwellung von Gesicht, Zunge oder Hals, Kreislaufproblemen oder wenn es sich schnell ausbreitet. Das Lebensmittel danach nicht noch einmal selbst testen, sondern einen Allergietest machen lassen."
  },
  "kopf": {
   "emergency": true,
   "title": "Wann Kopfschmerzen ein Notfall sind",
   "text": "Sofort 112 rufen, wenn sie schlagartig und so stark wie nie kommen, nach einem Sturz auftreten oder mit Lähmung, Sprach- oder Sehstörung, Verwirrtheit, steifem Nacken oder Fieber."
  },
  "bauch": {
   "emergency": true,
   "title": "Wann es ein Notfall ist",
   "text": "Sofort 112 rufen bei plötzlichen, sehr starken Schmerzen, hartem Bauch, Blut im Erbrochenen, blutigem oder schwarzem Stuhl oder Kreislaufproblemen. Mit Fieber oder wenn es nicht nachlässt: noch am selben Tag zum Arzt."
  },
  "herzrasen": {
   "emergency": true,
   "title": "Wann Herzrasen ein Notfall ist",
   "text": "Sofort 112 rufen, wenn Brustschmerz, Atemnot, Ohnmacht oder starker Schwindel dazukommen. Kommt es öfter vor: ein EKG machen lassen."
  },
  "schwindel": {
   "emergency": true,
   "title": "Wann Schwindel ein Notfall ist",
   "text": "Sofort 112 rufen bei Lähmung, hängendem Mundwinkel, Sprach- oder Sehstörung, starken Kopfschmerzen, Brustschmerz oder Ohnmacht."
  },
  "durchfall": {
   "emergency": false,
   "title": "Wann du zum Arzt solltest",
   "text": "Bei Blut im Stuhl, hohem Fieber, starken Schmerzen, wenn du kaum trinken kannst oder es länger als drei Tage dauert."
  },
  "gelenke": {
   "emergency": false,
   "title": "Wann du zum Arzt solltest",
   "text": "Ist ein Gelenk plötzlich rot, heiß und dick, oder hast du Fieber: noch am selben Tag zum Arzt."
  }
 },
 "disclaimer": "Ein Zusammenhang ist noch kein Beweis. Neue, starke oder häufige Beschwerden bitte ärztlich abklären lassen.",
 "triggers": [
  {
   "key": "milk",
   "label": "Milch und Milchprodukte",
   "short": "Milch",
   "tag": "dairy",
   "words": [
    "milch",
    "joghurt",
    "jogurt",
    "skyr",
    "quark",
    "käse",
    "feta",
    "mozzarella",
    "parmesan",
    "gouda",
    "camembert",
    "ricotta",
    "mascarpone",
    "halloumi",
    "raclette",
    "sahne",
    "schmand",
    "crème fraîche",
    "creme fraiche",
    "kefir",
    "ayran",
    "lassi",
    "=latte",
    "latte macchiato",
    "eiskaffee",
    "cappuccino",
    "flat white",
    "pudding",
    "milchreis",
    "tzatziki",
    "zaziki",
    "tsatsiki",
    "pizza",
    "lasagne",
    "carbonara",
    "käsespätzle",
    "cheeseburger",
    "tiramisu",
    "=eis",
    "eiscreme",
    "speiseeis",
    "eisbecher",
    "softeis",
    "whey",
    "molke",
    "milka",
    "pesto",
    "=brie",
    "=butter",
    "kräuterbutter",
    "butterbrot"
   ],
   "none": [
    "laktosefrei",
    "milchfrei",
    "vegan"
   ],
   "not": [
    "hafermilch",
    "mandelmilch",
    "sojamilch",
    "kokosmilch",
    "reismilch",
    "cashewmilch",
    "sojajoghurt",
    "soja-joghurt",
    "kokosjoghurt",
    "sojaquark",
    "chiapudding",
    "chia-pudding",
    "milchsäure",
    "leberkäse",
    "fleischkäse"
   ],
   "next": "Sicher klären: H2-Atemtest auf Laktose beim Arzt. Zum Testen reicht es oft, auf laktosefrei umzusteigen."
  },
  {
   "key": "gluten",
   "label": "Weizen und Gluten",
   "short": "Weizen",
   "words": [
    "weizen",
    "dinkel",
    "roggen",
    "gerste",
    "graupen",
    "bulgur",
    "couscous",
    "grieß",
    "seitan",
    "brot",
    "brötchen",
    "semmel",
    "breze",
    "baguette",
    "ciabatta",
    "toast",
    "knäcke",
    "nudel",
    "pasta",
    "spaghetti",
    "penne",
    "lasagne",
    "spätzle",
    "tortellini",
    "ravioli",
    "gnocchi",
    "pizza",
    "flammkuchen",
    "kuchen",
    "torte",
    "keks",
    "waffel",
    "croissant",
    "muffin",
    "donut",
    "pfannkuchen",
    "pancake",
    "wrap",
    "burger",
    "sandwich",
    "döner",
    "dürüm",
    "fladenbrot",
    "pita",
    "panade",
    "paniert",
    "schnitzel",
    "nuggets",
    "ramen",
    "bier",
    "müsli",
    "mehl",
    "sojasoße",
    "sojasauce"
   ],
   "none": [
    "glutenfrei"
   ],
   "not": [
    "putenschnitzel",
    "reisnudel",
    "glasnudel",
    "linsennudel",
    "linsenpasta",
    "kichererbsennudel",
    "kichererbsenmehl",
    "mandelmehl",
    "reiswaffel",
    "maiswaffel",
    "buchweizen",
    "zucchininudel",
    "konjaknudel",
    "schnitzel natur",
    "reismehl",
    "maismehl",
    "kartoffelmehl"
   ],
   "next": "Wichtig: Erst beim Arzt auf Zöliakie testen lassen, solange du noch Gluten isst. Lässt du es vorher weg, kann der Test falsch unauffällig sein."
  },
  {
   "key": "egg",
   "label": "Ei",
   "short": "Ei",
   "words": [
    "=ei",
    "=eier",
    "=eiern",
    "rührei",
    "spiegelei",
    "omelett",
    "omelette",
    "eiersalat",
    "frittata",
    "mayonnaise",
    "=mayo",
    "pfannkuchen",
    "pancake",
    "carbonara",
    "aioli",
    "shakshuka",
    "tiramisu",
    "hühnerei"
   ],
   "none": [
    "vegan",
    "eifrei"
   ],
   "not": [],
   "next": "Bei Juckreiz, Schwellung oder Atemnot: Allergietest statt Selbstversuch."
  },
  {
   "key": "nuts",
   "label": "Nüsse",
   "short": "Nüsse",
   "words": [
    "nuss",
    "nüsse",
    "mandel",
    "cashew",
    "pistazie",
    "pekan",
    "macadamia",
    "nutella",
    "nougat",
    "marzipan",
    "studentenfutter",
    "pesto"
   ],
   "not": [
    "muskatnuss",
    "kokosnuss",
    "erdnuss",
    "erdnüsse"
   ],
   "next": "Bei Juckreiz, Schwellung oder Atemnot: Allergietest statt Selbstversuch."
  },
  {
   "key": "peanut",
   "label": "Erdnuss",
   "short": "Erdnuss",
   "words": [
    "erdnuss",
    "erdnüsse",
    "snickers",
    "erdnussflips"
   ],
   "not": [
    "erdnussöl"
   ],
   "next": "Bei Juckreiz, Schwellung oder Atemnot: Allergietest statt Selbstversuch."
  },
  {
   "key": "soy",
   "label": "Soja",
   "short": "Soja",
   "words": [
    "soja",
    "tofu",
    "tempeh",
    "edamame",
    "=miso",
    "misosuppe",
    "misopaste",
    "teriyaki"
   ],
   "not": [],
   "next": "Bei Juckreiz, Schwellung oder Atemnot: Allergietest statt Selbstversuch."
  },
  {
   "key": "fish",
   "label": "Fisch",
   "short": "Fisch",
   "tag": "fish",
   "words": [
    "fisch",
    "lachs",
    "hering",
    "matjes",
    "makrele",
    "sardine",
    "sardelle",
    "forelle",
    "kabeljau",
    "dorsch",
    "zander",
    "dorade",
    "scholle",
    "sushi"
   ],
   "not": [
    "tintenfisch"
   ],
   "next": "Bei Juckreiz, Schwellung oder Atemnot: Allergietest statt Selbstversuch."
  },
  {
   "key": "shellfish",
   "label": "Meeresfrüchte",
   "short": "Meeresfrüchte",
   "words": [
    "garnele",
    "shrimp",
    "scampi",
    "krabbe",
    "krebs",
    "hummer",
    "muschel",
    "tintenfisch",
    "calamari",
    "meeresfrüchte",
    "frutti di mare",
    "auster"
   ],
   "not": [],
   "next": "Bei Juckreiz, Schwellung oder Atemnot: Allergietest statt Selbstversuch."
  },
  {
   "key": "onion",
   "label": "Zwiebel, Knoblauch, Lauch",
   "short": "Zwiebel und Knoblauch",
   "words": [
    "zwiebel",
    "knoblauch",
    "lauch",
    "porree",
    "schalotte",
    "aioli",
    "tzatziki",
    "zaziki",
    "tsatsiki",
    "döner",
    "dürüm",
    "hummus",
    "gulasch",
    "bärlauch"
   ],
   "not": [
    "schnittlauch"
   ],
   "next": "Nur das Grüne der Frühlingszwiebel und Knoblauch-Öl sind oft verträglicher."
  },
  {
   "key": "legumes",
   "label": "Hülsenfrüchte",
   "short": "Hülsenfrüchte",
   "words": [
    "linse",
    "bohne",
    "kichererbse",
    "erbse",
    "hummus",
    "falafel",
    "=dal",
    "=dhal",
    "chili con",
    "chili sin",
    "edamame",
    "lupine"
   ],
   "not": [
    "kaffeebohne",
    "kakaobohne",
    "zuckererbse"
   ],
   "next": "Kleine Mengen, gut abgespült aus der Dose, sind oft verträglicher."
  },
  {
   "key": "cabbage",
   "label": "Kohl und Brokkoli",
   "short": "Kohl",
   "words": [
    "kohl",
    "brokkoli",
    "broccoli",
    "sauerkraut",
    "rotkraut",
    "krautsalat",
    "coleslaw",
    "wirsing",
    "kimchi",
    "kohlrabi",
    "pak choi"
   ],
   "not": [
    "kohlenhydrat",
    "holzkohle",
    "kohlensäure"
   ],
   "next": "Gut gegart und in kleinen Mengen oft verträglicher."
  },
  {
   "key": "tomato",
   "label": "Tomate",
   "short": "Tomate",
   "words": [
    "tomate",
    "ketchup",
    "pizza",
    "bolognese",
    "arrabbiata",
    "passata",
    "gazpacho",
    "shakshuka",
    "letscho",
    "napoli"
   ],
   "not": [],
   "next": "Bei Sodbrennen vor allem abends weglassen."
  },
  {
   "key": "citrus",
   "label": "Zitrusfrüchte",
   "short": "Zitrus",
   "words": [
    "orange",
    "o-saft",
    "mandarine",
    "clementine",
    "grapefruit",
    "zitrone",
    "limette",
    "limonade"
   ],
   "not": [
    "orangenblüte",
    "zitronengras"
   ],
   "next": "Bei Sodbrennen vor allem auf leeren Magen und abends weglassen."
  },
  {
   "key": "fructose",
   "label": "Obst mit viel Fruchtzucker",
   "short": "Fruchtzucker",
   "words": [
    "apfel",
    "äpfel",
    "birne",
    "mango",
    "kirsche",
    "melone",
    "pflaume",
    "zwetschge",
    "pfirsich",
    "aprikose",
    "nektarine",
    "traube",
    "rosine",
    "dattel",
    "feige",
    "trockenobst",
    "honig",
    "agavendicksaft",
    "smoothie",
    "fruchtsaft",
    "multivitaminsaft"
   ],
   "not": [
    "granatapfel",
    "apfelessig",
    "erdäpfel"
   ],
   "next": "Sicher klären: H2-Atemtest auf Fruktose beim Arzt."
  },
  {
   "key": "chocolate",
   "label": "Schokolade und Kakao",
   "short": "Schokolade",
   "words": [
    "schoko",
    "kakao",
    "nutella",
    "praline",
    "brownie",
    "milka",
    "snickers",
    "kinderriegel",
    "mousse au chocolat"
   ],
   "not": [
    "kakaobutter"
   ]
  },
  {
   "key": "caffeine",
   "label": "Kaffee und Koffein",
   "short": "Koffein",
   "tag": "caffeine",
   "words": [
    "kaffee",
    "coffee",
    "espresso",
    "cappuccino",
    "latte macchiato",
    "flat white",
    "=latte",
    "americano",
    "=cola",
    "coca-cola",
    "pepsi",
    "=energy",
    "energydrink",
    "red bull",
    "schwarztee",
    "schwarzer tee",
    "grüner tee",
    "grüntee",
    "matcha",
    "club-mate",
    "club mate",
    "mate-tee",
    "eistee",
    "pre-workout"
   ],
   "none": [
    "entkoffeiniert",
    "koffeinfrei",
    "decaf"
   ],
   "not": [
    "malzkaffee",
    "getreidekaffee",
    "kaffeesahne"
   ],
   "next": "Nicht von heute auf morgen aufhören: Ein plötzlicher Stopp kann selbst ein paar Tage Kopfschmerzen machen. Über eine Woche ausschleichen."
  },
  {
   "key": "alcohol",
   "label": "Alkohol",
   "short": "Alkohol",
   "tag": "alcohol",
   "words": [
    "=bier",
    "weißbier",
    "weizenbier",
    "pils",
    "radler",
    "=wein",
    "rotwein",
    "weißwein",
    "glühwein",
    "roséwein",
    "weinschorle",
    "sekt",
    "prosecco",
    "champagner",
    "aperol",
    "wodka",
    "vodka",
    "whisky",
    "whiskey",
    "=gin",
    "gin tonic",
    "=rum",
    "schnaps",
    "likör",
    "cocktail",
    "tequila",
    "hugo spritz"
   ],
   "none": [
    "alkoholfrei"
   ],
   "not": [
    "insekt"
   ]
  },
  {
   "key": "sugar",
   "label": "Süßes und viel Zucker",
   "short": "Zucker",
   "tag": "sugar",
   "words": [
    "zucker",
    "süßigkeit",
    "gummibär",
    "haribo",
    "bonbon",
    "kuchen",
    "torte",
    "keks",
    "=eis",
    "eiscreme",
    "eisbecher",
    "softeis",
    "=cola",
    "coca-cola",
    "limo",
    "fanta",
    "sprite",
    "eistee",
    "donut",
    "muffin",
    "marmelade",
    "nutella",
    "schoko",
    "nougat",
    "brownie",
    "milka",
    "snickers",
    "baklava",
    "tiramisu",
    "pudding",
    "energydrink",
    "red bull",
    "sirup"
   ],
   "none": [
    "zuckerfrei",
    "ohne zucker",
    "ungesüßt"
   ],
   "not": [
    "zuckerschote",
    "zuckererbse",
    "zuckermais",
    "cola zero",
    "cola light",
    "chiapudding",
    "chia-pudding",
    "tortellini",
    "pfannkuchen",
    "reibekuchen",
    "flammkuchen",
    "zwiebelkuchen"
   ]
  },
  {
   "key": "sweetener",
   "label": "Süßstoff und Zuckerersatz",
   "short": "Süßstoff",
   "words": [
    "süßstoff",
    "zuckerfrei",
    "cola zero",
    "cola light",
    "=zero",
    "=light",
    "pepsi max",
    "erythrit",
    "xylit",
    "sorbit",
    "maltit",
    "stevia",
    "aspartam",
    "kaugummi",
    "proteinriegel",
    "eiweißriegel",
    "protein bar"
   ],
   "not": []
  },
  {
   "key": "spicy",
   "label": "Scharfes Essen",
   "short": "Scharfes",
   "words": [
    "scharf",
    "chili",
    "jalapeño",
    "jalapeno",
    "sriracha",
    "harissa",
    "tabasco",
    "peperoni",
    "cayenne",
    "kimchi",
    "sambal",
    "wasabi",
    "currypaste",
    "vindaloo"
   ],
   "not": [
    "nicht scharf"
   ]
  },
  {
   "key": "fatty",
   "label": "Fettiges und Frittiertes",
   "short": "Fettiges",
   "minFat": 30,
   "words": [
    "pommes",
    "frittiert",
    "kartoffelchips",
    "=chips",
    "burger",
    "döner",
    "dürüm",
    "bratwurst",
    "currywurst",
    "pizza",
    "schnitzel",
    "nuggets",
    "chicken wings",
    "croissant",
    "speck",
    "bacon",
    "mayonnaise",
    "=mayo",
    "carbonara",
    "fast food",
    "fastfood",
    "mcdonald",
    "leberkäse",
    "käsespätzle",
    "berliner",
    "calamari",
    "reibekuchen",
    "kartoffelpuffer"
   ],
   "not": [
    "putenschnitzel"
   ]
  },
  {
   "key": "aged",
   "label": "Gereiftes und Histaminreiches",
   "short": "Histaminreiches",
   "words": [
    "rotwein",
    "sekt",
    "prosecco",
    "champagner",
    "salami",
    "schinken",
    "parmesan",
    "camembert",
    "blauschimmel",
    "gorgonzola",
    "alter gouda",
    "bergkäse",
    "raclette",
    "sauerkraut",
    "kimchi",
    "sojasoße",
    "sojasauce",
    "thunfisch",
    "makrele",
    "hering",
    "sardelle",
    "sardine",
    "räucherlachs",
    "räucherfisch",
    "balsamico",
    "=miso",
    "misosuppe",
    "misopaste"
   ],
   "not": [
    "insekt",
    "kochschinken"
   ]
  },
  {
   "key": "processed",
   "label": "Wurst und verarbeitetes Fleisch",
   "short": "Wurst",
   "words": [
    "wurst",
    "würstchen",
    "salami",
    "schinken",
    "speck",
    "bacon",
    "leberkäse",
    "fleischkäse",
    "hotdog",
    "hot dog",
    "mortadella",
    "aufschnitt",
    "chorizo",
    "landjäger",
    "kassler"
   ],
   "none": [
    "vegan",
    "vegetarisch"
   ],
   "not": []
  },
  {
   "key": "redmeat",
   "label": "Rind, Schwein, Lamm",
   "short": "Rotes Fleisch",
   "none": [
    "vegan",
    "vegetarisch",
    "veggie",
    "chicken",
    "hähnchen"
   ],
   "words": [
    "rind",
    "schwein",
    "lamm",
    "kalb",
    "steak",
    "hackfleisch",
    "gulasch",
    "frikadelle",
    "bulette",
    "bolognese",
    "burger",
    "gyros",
    "döner",
    "kebab",
    "cevapcici",
    "köfte",
    "roastbeef",
    "chili con carne",
    "wiener schnitzel"
   ],
   "not": [
    "rinderbrühe",
    "thunfischsteak",
    "lachssteak"
   ]
  },
  {
   "key": "mushroom",
   "label": "Pilze",
   "short": "Pilze",
   "words": [
    "pilz",
    "champignon",
    "pfifferling",
    "steinpilz",
    "shiitake"
   ],
   "not": []
  },
  {
   "key": "fizzy",
   "label": "Getränke mit Kohlensäure",
   "short": "Kohlensäure",
   "words": [
    "=cola",
    "coca-cola",
    "pepsi",
    "cola zero",
    "cola light",
    "limo",
    "fanta",
    "sprite",
    "sprudel",
    "mineralwasser",
    "schorle",
    "=bier",
    "weißbier",
    "radler",
    "sekt",
    "prosecco",
    "energydrink",
    "red bull",
    "tonic"
   ],
   "not": [
    "stilles mineralwasser",
    "mineralwasser still",
    "insekt"
   ]
  },
  {
   "key": "late",
   "label": "Spätes Essen (ab 21 Uhr)",
   "short": "Spätes Essen",
   "pattern": true
  },
  {
   "key": "big",
   "label": "Sehr große Mahlzeit (ab 900 kcal)",
   "short": "Große Mahlzeit",
   "pattern": true
  }
 ],
 "defaultNext": "Zwei Wochen weglassen, dann bewusst wieder essen. Kommt die Beschwerde beides Mal passend, ist der Verdacht gut begründet.",
 "slots": [
  {
   "key": "breakfast",
   "label": "Frühstück",
   "minutes": 480
  },
  {
   "key": "lunch",
   "label": "Mittagessen",
   "minutes": 750
  },
  {
   "key": "snack",
   "label": "Snack oder Getränk",
   "minutes": 930
  },
  {
   "key": "dinner",
   "label": "Abendessen",
   "minutes": 1140
  }
 ]
}
"""#
}
