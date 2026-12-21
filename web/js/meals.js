// Personalisierter Essensplan – 1:1 aus Core/Nutrition/MealPlanner.swift und Recipes.swift
// (iPhone-App 0.5). Gleiche 71 Gerichte, gleiche Regeln, gleiche Rotation – Web und App zeigen
// am selben Tag für dieselbe Person denselben Plan. Nährwerte sind Schätzungen aus typischen
// Zutatenmengen, keine Laboranalyse. Regeln vereinfacht nach DGE, ESC/EAS, ADA, EULAR – keine Diät-Therapie.

import * as L from './labs.js';
import { medicationsText } from './profiles.js';

const fin = Number.isFinite;
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const de = (v, d = 0) => (fin(v) ? v.toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d }) : '–');

export const SLOTS = ['breakfast', 'lunch', 'dinner', 'snack'];
export const SLOT_LABEL = { breakfast: 'Frühstück', lunch: 'Mittagessen', dinner: 'Abendessen', snack: 'Snack' };
export const SLOT_SHARE = { breakfast: 0.25, lunch: 0.35, dinner: 0.3, snack: 0.1 };

export const RECIPES = [
  {"id": "haferbrei-beeren", "name": "Haferbrei mit Beeren und Walnüssen", "slots": ["breakfast"], "kcal": 420, "protein": 14, "carbs": 55, "fat": 15, "satFat": 2.5, "fiber": 9, "sugar": 14, "salt": 0.2, "minutes": 10, "source": "vegetarian", "allergens": ["milk", "gluten", "nuts"], "tags": ["lowGI", "omega3", "wholeGrain"], "ingredients": ["60 g Haferflocken", "250 ml Milch 1,5 %", "100 g Beeren (TK)", "15 g Walnüsse", "Zimt"]},
  {"id": "overnight-oats-skyr", "name": "Overnight Oats mit Skyr und Apfel", "slots": ["breakfast"], "kcal": 390, "protein": 24, "carbs": 52, "fat": 8, "satFat": 2, "fiber": 7, "sugar": 18, "salt": 0.2, "minutes": 5, "source": "vegetarian", "allergens": ["milk", "gluten"], "tags": ["lowGI", "wholeGrain"], "ingredients": ["50 g Haferflocken", "150 g Skyr", "100 ml Milch", "1 kleiner Apfel", "1 TL Leinsamen"]},
  {"id": "brot-ruehrei-avocado", "name": "Vollkornbrot mit Rührei und Avocado", "slots": ["breakfast"], "kcal": 450, "protein": 22, "carbs": 32, "fat": 25, "satFat": 5, "fiber": 9, "sugar": 3, "salt": 1.3, "minutes": 10, "source": "vegetarian", "allergens": ["gluten", "egg"], "tags": ["b12", "vitD", "folate", "wholeGrain"], "ingredients": ["2 Scheiben Vollkornbrot", "2 Eier", "½ Avocado", "Tomate", "Schnittlauch"]},
  {"id": "quark-leinoel", "name": "Kräuterquark mit Leinöl, Gurke und Vollkornbrot", "slots": ["breakfast", "dinner"], "kcal": 380, "protein": 30, "carbs": 30, "fat": 14, "satFat": 2.5, "fiber": 5, "sugar": 7, "salt": 1, "minutes": 5, "source": "vegetarian", "allergens": ["milk", "gluten"], "tags": ["omega3", "lowGI", "wholeGrain"], "ingredients": ["150 g Magerquark", "1 EL Leinöl", "½ Gurke", "1 Scheibe Vollkornbrot", "Kräuter"]},
  {"id": "joghurt-nuss", "name": "Naturjoghurt mit Nüssen und Leinsamen", "slots": ["breakfast", "snack"], "kcal": 360, "protein": 16, "carbs": 28, "fat": 20, "satFat": 4, "fiber": 6, "sugar": 14, "salt": 0.2, "minutes": 3, "source": "vegetarian", "allergens": ["milk", "nuts"], "tags": ["lowGI", "omega3"], "ingredients": ["200 g Naturjoghurt 1,5 %", "20 g Nüsse", "1 EL Leinsamen", "½ Apfel"]},
  {"id": "brot-lachs", "name": "Vollkornbrot mit Räucherlachs und Frischkäse", "slots": ["breakfast"], "kcal": 410, "protein": 26, "carbs": 34, "fat": 17, "satFat": 6, "fiber": 6, "sugar": 3, "salt": 2.6, "minutes": 5, "source": "fish", "allergens": ["fish", "milk", "gluten"], "tags": ["omega3", "vitD", "b12", "wholeGrain"], "ingredients": ["2 Scheiben Vollkornbrot", "60 g Räucherlachs", "30 g Frischkäse", "Gurke", "Dill"]},
  {"id": "ruehrtofu", "name": "Rührtofu mit Spinat auf Vollkornbrot", "slots": ["breakfast"], "kcal": 400, "protein": 24, "carbs": 34, "fat": 17, "satFat": 2.5, "fiber": 8, "sugar": 3, "salt": 1.2, "minutes": 12, "source": "vegan", "allergens": ["soy", "gluten"], "tags": ["ironRich", "folate", "wholeGrain"], "ingredients": ["150 g Tofu natur", "50 g Babyspinat", "2 Scheiben Vollkornbrot", "Kurkuma", "1 TL Rapsöl"]},
  {"id": "chia-pudding", "name": "Chiapudding mit Sojadrink und Mango", "slots": ["breakfast"], "kcal": 340, "protein": 12, "carbs": 32, "fat": 17, "satFat": 2, "fiber": 12, "sugar": 15, "salt": 0.1, "minutes": 5, "source": "vegan", "allergens": ["soy"], "tags": ["omega3", "vitC"], "ingredients": ["30 g Chiasamen", "200 ml Sojadrink", "80 g Mango", "10 g Mandelblättchen"]},
  {"id": "omelett-feta", "name": "Gemüse-Omelett mit Feta", "slots": ["breakfast", "dinner"], "kcal": 380, "protein": 26, "carbs": 8, "fat": 27, "satFat": 10, "fiber": 3, "sugar": 5, "salt": 1.6, "minutes": 12, "source": "vegetarian", "allergens": ["egg", "milk"], "tags": ["lowGI", "b12", "vitD"], "ingredients": ["3 Eier", "30 g Feta", "Paprika", "Zwiebel", "Spinat", "1 TL Olivenöl"]},
  {"id": "buchweizen-porridge", "name": "Buchweizen-Porridge mit Birne und Zimt", "slots": ["breakfast"], "kcal": 380, "protein": 11, "carbs": 62, "fat": 9, "satFat": 1.5, "fiber": 8, "sugar": 16, "salt": 0.1, "minutes": 15, "source": "vegan", "allergens": ["soy"], "tags": ["wholeGrain"], "ingredients": ["60 g Buchweizenflocken", "250 ml Sojadrink", "1 Birne", "Zimt", "1 TL Walnüsse"]},
  {"id": "brot-huettenkaese", "name": "Vollkornbrot mit Hüttenkäse, Tomate und Kresse", "slots": ["breakfast", "dinner"], "kcal": 340, "protein": 24, "carbs": 36, "fat": 9, "satFat": 4, "fiber": 7, "sugar": 5, "salt": 1.5, "minutes": 5, "source": "vegetarian", "allergens": ["milk", "gluten"], "tags": ["lowGI", "wholeGrain"], "ingredients": ["2 Scheiben Vollkornbrot", "150 g Hüttenkäse", "2 Tomaten", "Kresse"]},
  {"id": "smoothie-bowl", "name": "Grüne Smoothie-Bowl mit Haferflocken", "slots": ["breakfast"], "kcal": 360, "protein": 13, "carbs": 55, "fat": 9, "satFat": 1.5, "fiber": 9, "sugar": 24, "salt": 0.1, "minutes": 7, "source": "vegan", "allergens": ["gluten", "soy"], "tags": ["vitC", "folate"], "ingredients": ["1 Banane", "50 g Spinat", "100 g Beeren", "200 ml Sojadrink", "30 g Haferflocken", "1 TL Hanfsamen"]},
  {"id": "bircher-muesli", "name": "Bircher-Müsli mit Apfel und Mandeln", "slots": ["breakfast"], "kcal": 400, "protein": 13, "carbs": 56, "fat": 14, "satFat": 2, "fiber": 8, "sugar": 20, "salt": 0.1, "minutes": 5, "source": "vegetarian", "allergens": ["milk", "nuts", "gluten"], "tags": ["wholeGrain"], "ingredients": ["50 g Haferflocken", "150 g Joghurt", "1 Apfel gerieben", "15 g Mandeln", "Zitronensaft"]},
  {"id": "spiegelei-spinat", "name": "Spiegelei auf Spinat mit Vollkorntoast", "slots": ["breakfast"], "kcal": 380, "protein": 21, "carbs": 28, "fat": 20, "satFat": 5, "fiber": 6, "sugar": 2, "salt": 1.1, "minutes": 10, "source": "vegetarian", "allergens": ["egg", "gluten"], "tags": ["ironRich", "folate", "vitD", "b12", "wholeGrain"], "ingredients": ["2 Eier", "150 g Spinat", "1 Knoblauchzehe", "2 Scheiben Vollkorntoast", "1 TL Olivenöl"]},
  {"id": "hafer-pfannkuchen", "name": "Haferflocken-Pfannkuchen mit Quark und Beeren", "slots": ["breakfast"], "kcal": 430, "protein": 30, "carbs": 50, "fat": 11, "satFat": 3, "fiber": 6, "sugar": 14, "salt": 0.4, "minutes": 15, "source": "vegetarian", "allergens": ["egg", "milk", "gluten"], "tags": ["wholeGrain"], "ingredients": ["50 g Haferflocken", "1 Ei", "100 g Magerquark", "100 g Beeren", "50 ml Milch"]},
  {"id": "brot-hummus", "name": "Vollkornbrot mit Hummus und Paprika", "slots": ["breakfast", "dinner"], "kcal": 380, "protein": 14, "carbs": 46, "fat": 15, "satFat": 2, "fiber": 10, "sugar": 5, "salt": 1.3, "minutes": 5, "source": "vegan", "allergens": ["gluten", "sesame"], "tags": ["vitC", "ironRich", "wholeGrain", "lowGI"], "ingredients": ["2 Scheiben Vollkornbrot", "60 g Hummus", "1 rote Paprika", "Petersilie"]},
  {"id": "linsen-dal", "name": "Rote-Linsen-Dal mit Naturreis", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 24, "carbs": 78, "fat": 11, "satFat": 1.5, "fiber": 15, "sugar": 8, "salt": 1.4, "minutes": 30, "source": "vegan", "allergens": [], "tags": ["ironRich", "folate", "lowGI", "potassium", "wholeGrain"], "ingredients": ["80 g rote Linsen", "50 g Naturreis", "Tomaten (Dose)", "Zwiebel, Ingwer, Knoblauch", "Currypulver", "1 TL Rapsöl", "Koriander"]},
  {"id": "ofenlachs-brokkoli", "name": "Ofenlachs mit Brokkoli und Kartoffeln", "slots": ["lunch", "dinner"], "kcal": 560, "protein": 36, "carbs": 42, "fat": 26, "satFat": 4, "fiber": 8, "sugar": 5, "salt": 0.9, "minutes": 30, "source": "fish", "allergens": ["fish"], "tags": ["omega3", "vitD", "b12", "potassium", "vitC"], "ingredients": ["130 g Lachsfilet", "250 g Brokkoli", "200 g Kartoffeln", "Zitrone", "1 TL Olivenöl", "Dill"]},
  {"id": "haehnchen-quinoa", "name": "Hähnchen-Quinoa-Bowl mit Gemüse", "slots": ["lunch", "dinner"], "kcal": 540, "protein": 42, "carbs": 52, "fat": 16, "satFat": 3, "fiber": 9, "sugar": 7, "salt": 1.2, "minutes": 25, "source": "poultry", "allergens": [], "tags": ["lowGI", "vitC"], "ingredients": ["130 g Hähnchenbrust", "60 g Quinoa", "Paprika, Gurke, Tomate", "Kichererbsen (50 g)", "Zitronen-Olivenöl-Dressing"]},
  {"id": "chili-sin-carne", "name": "Chili sin Carne mit Kidneybohnen", "slots": ["lunch", "dinner"], "kcal": 480, "protein": 22, "carbs": 64, "fat": 12, "satFat": 2, "fiber": 18, "sugar": 12, "salt": 1.5, "minutes": 35, "source": "vegan", "allergens": [], "tags": ["ironRich", "lowGI", "potassium", "vitC"], "ingredients": ["150 g Kidneybohnen", "100 g Mais", "Paprika, Zwiebel", "Tomaten (Dose)", "Chili, Kreuzkümmel", "1 TL Rapsöl", "Vollkornbrot oder Reis"]},
  {"id": "linsen-bolognese", "name": "Vollkornnudeln mit Linsen-Bolognese", "slots": ["lunch", "dinner"], "kcal": 560, "protein": 27, "carbs": 82, "fat": 12, "satFat": 2, "fiber": 16, "sugar": 12, "salt": 1.3, "minutes": 30, "source": "vegan", "allergens": ["gluten", "celery"], "tags": ["ironRich", "lowGI", "wholeGrain"], "ingredients": ["80 g Vollkornnudeln", "60 g Tellerlinsen", "Möhre, Sellerie, Zwiebel", "Tomaten passiert", "1 TL Olivenöl", "Oregano"]},
  {"id": "kichererbsen-curry", "name": "Kichererbsen-Spinat-Curry mit Reis", "slots": ["lunch", "dinner"], "kcal": 540, "protein": 19, "carbs": 76, "fat": 16, "satFat": 6, "fiber": 13, "sugar": 9, "salt": 1.4, "minutes": 30, "source": "vegan", "allergens": [], "tags": ["ironRich", "folate", "vitC"], "ingredients": ["150 g Kichererbsen", "150 g Spinat", "100 ml Kokosmilch light", "Tomaten", "60 g Basmatireis", "Currypaste"]},
  {"id": "puten-paprika", "name": "Putenpfanne mit Paprika und Vollkornreis", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 40, "carbs": 58, "fat": 12, "satFat": 2.5, "fiber": 7, "sugar": 8, "salt": 1.3, "minutes": 25, "source": "poultry", "allergens": [], "tags": ["vitC", "wholeGrain", "b12"], "ingredients": ["130 g Putenbrust", "2 Paprika", "Zwiebel", "60 g Vollkornreis", "Paprikapulver", "1 TL Rapsöl"]},
  {"id": "forelle-kartoffelsalat", "name": "Gebratene Forelle mit Kartoffelsalat (Essig-Öl)", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 32, "carbs": 40, "fat": 24, "satFat": 3.5, "fiber": 5, "sugar": 4, "salt": 1.4, "minutes": 30, "source": "fish", "allergens": ["fish", "mustard"], "tags": ["omega3", "vitD", "b12", "potassium"], "ingredients": ["1 Forellenfilet (130 g)", "200 g Kartoffeln", "Gurke, Radieschen", "Essig, Senf, Rapsöl", "Schnittlauch"]},
  {"id": "minestrone-bohnen", "name": "Minestrone mit weißen Bohnen", "slots": ["lunch", "dinner"], "kcal": 380, "protein": 16, "carbs": 54, "fat": 9, "satFat": 1.5, "fiber": 13, "sugar": 10, "salt": 1.6, "minutes": 35, "source": "vegan", "allergens": ["celery", "gluten"], "tags": ["potassium", "lowGI", "vitC"], "ingredients": ["120 g weiße Bohnen", "Möhre, Sellerie, Zucchini", "Tomaten", "30 g Vollkornnudeln", "Gemüsebrühe", "Basilikum"]},
  {"id": "rind-brokkoli", "name": "Rinderstreifen mit Brokkoli und Reis", "slots": ["lunch", "dinner"], "kcal": 560, "protein": 38, "carbs": 56, "fat": 18, "satFat": 6, "fiber": 6, "sugar": 6, "salt": 1.9, "minutes": 25, "source": "redMeat", "allergens": ["soy"], "tags": ["ironRich", "b12", "vitC"], "ingredients": ["120 g Rinderhüfte", "250 g Brokkoli", "60 g Reis", "Sojasoße", "Ingwer, Knoblauch", "1 TL Rapsöl"]},
  {"id": "tofu-wok", "name": "Tofu-Gemüse-Wok mit Vollkornnudeln", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 26, "carbs": 62, "fat": 17, "satFat": 2.5, "fiber": 10, "sugar": 10, "salt": 1.8, "minutes": 25, "source": "vegan", "allergens": ["soy", "gluten", "sesame"], "tags": ["ironRich", "vitC", "wholeGrain"], "ingredients": ["150 g Tofu", "Pak Choi, Möhre, Paprika", "70 g Vollkornnudeln", "Sojasoße", "Sesam", "1 TL Rapsöl"]},
  {"id": "bulgur-salat", "name": "Bulgursalat mit Kichererbsen und Feta", "slots": ["lunch", "dinner"], "kcal": 500, "protein": 20, "carbs": 62, "fat": 18, "satFat": 6, "fiber": 12, "sugar": 7, "salt": 1.6, "minutes": 20, "source": "vegetarian", "allergens": ["gluten", "milk"], "tags": ["wholeGrain", "vitC"], "ingredients": ["60 g Bulgur", "100 g Kichererbsen", "30 g Feta", "Gurke, Tomate, Petersilie", "Zitrone, Olivenöl"]},
  {"id": "ofenkartoffel-quark", "name": "Ofenkartoffeln mit Kräuterquark und Gurkensalat", "slots": ["lunch", "dinner"], "kcal": 440, "protein": 26, "carbs": 58, "fat": 10, "satFat": 4, "fiber": 7, "sugar": 7, "salt": 0.9, "minutes": 40, "source": "vegetarian", "allergens": ["milk"], "tags": ["potassium"], "ingredients": ["300 g Kartoffeln", "200 g Magerquark", "Kräuter", "1 Gurke", "1 TL Olivenöl"]},
  {"id": "hering-pellkartoffeln", "name": "Hering mit Pellkartoffeln und Dill-Joghurt", "slots": ["lunch", "dinner"], "kcal": 540, "protein": 28, "carbs": 42, "fat": 28, "satFat": 6, "fiber": 6, "sugar": 6, "salt": 2.4, "minutes": 25, "source": "fish", "allergens": ["fish", "milk"], "tags": ["omega3", "vitD", "b12", "highPurine", "potassium"], "ingredients": ["2 Heringsfilets (100 g)", "250 g Kartoffeln", "100 g Joghurt", "Dill, Zwiebel", "Grüne Bohnen"]},
  {"id": "gefuellte-paprika", "name": "Gefüllte Paprika mit Hirse und Feta", "slots": ["lunch", "dinner"], "kcal": 460, "protein": 18, "carbs": 54, "fat": 18, "satFat": 7, "fiber": 8, "sugar": 12, "salt": 1.4, "minutes": 40, "source": "vegetarian", "allergens": ["milk"], "tags": ["vitC"], "ingredients": ["2 Paprika", "60 g Hirse", "40 g Feta", "Tomaten", "Zucchini", "Kräuter"]},
  {"id": "haehnchen-curry", "name": "Hähnchen-Gemüse-Curry mit Basmati", "slots": ["lunch", "dinner"], "kcal": 560, "protein": 38, "carbs": 62, "fat": 16, "satFat": 5, "fiber": 6, "sugar": 9, "salt": 1.5, "minutes": 30, "source": "poultry", "allergens": [], "tags": ["vitC", "b12"], "ingredients": ["130 g Hähnchenbrust", "Blumenkohl, Erbsen, Paprika", "100 ml Kokosmilch light", "60 g Basmatireis", "Currypaste"]},
  {"id": "linsensalat-walnuss", "name": "Linsensalat mit Rucola, Walnüssen und Apfel", "slots": ["lunch", "dinner"], "kcal": 470, "protein": 21, "carbs": 48, "fat": 20, "satFat": 2.5, "fiber": 14, "sugar": 10, "salt": 0.8, "minutes": 25, "source": "vegan", "allergens": ["nuts", "mustard"], "tags": ["ironRich", "folate", "lowGI", "omega3"], "ingredients": ["80 g Belugalinsen", "Rucola", "1 Apfel", "20 g Walnüsse", "Senf-Essig-Dressing", "Rote Zwiebel"]},
  {"id": "wrap-haehnchen", "name": "Vollkorn-Wrap mit Hähnchen und Salat", "slots": ["lunch", "dinner"], "kcal": 480, "protein": 34, "carbs": 46, "fat": 16, "satFat": 4, "fiber": 7, "sugar": 5, "salt": 1.8, "minutes": 15, "source": "poultry", "allergens": ["gluten", "milk"], "tags": ["wholeGrain"], "ingredients": ["1 großer Vollkornwrap", "100 g Hähnchenbrust", "Salat, Tomate, Gurke", "Joghurt-Kräuter-Soße"]},
  {"id": "kabeljau-senf", "name": "Kabeljau in Senfsoße mit Kartoffeln und Erbsen", "slots": ["lunch", "dinner"], "kcal": 480, "protein": 38, "carbs": 48, "fat": 12, "satFat": 5, "fiber": 8, "sugar": 6, "salt": 1.3, "minutes": 30, "source": "fish", "allergens": ["fish", "milk", "mustard"], "tags": ["b12", "potassium"], "ingredients": ["150 g Kabeljau", "200 g Kartoffeln", "100 g Erbsen", "Senf, Milch, wenig Butter"]},
  {"id": "spaghetti-spinat", "name": "Vollkorn-Spaghetti mit Spinat, Knoblauch und Parmesan", "slots": ["lunch", "dinner"], "kcal": 540, "protein": 22, "carbs": 74, "fat": 16, "satFat": 5, "fiber": 11, "sugar": 5, "salt": 1, "minutes": 20, "source": "vegetarian", "allergens": ["gluten", "milk"], "tags": ["ironRich", "folate", "wholeGrain"], "ingredients": ["90 g Vollkornspaghetti", "200 g Spinat", "Knoblauch", "15 g Parmesan", "1 EL Olivenöl", "Zitrone"]},
  {"id": "graupen-eintopf", "name": "Graupen-Gemüse-Eintopf", "slots": ["lunch", "dinner"], "kcal": 420, "protein": 14, "carbs": 70, "fat": 8, "satFat": 1, "fiber": 12, "sugar": 8, "salt": 1.7, "minutes": 40, "source": "vegan", "allergens": ["gluten", "celery"], "tags": ["lowGI", "potassium", "wholeGrain"], "ingredients": ["60 g Perlgraupen", "Möhre, Sellerie, Lauch, Kartoffel", "Gemüsebrühe", "Petersilie"]},
  {"id": "thunfisch-salat", "name": "Salat mit Thunfisch, Ei und Bohnen", "slots": ["lunch", "dinner"], "kcal": 450, "protein": 36, "carbs": 22, "fat": 24, "satFat": 4, "fiber": 7, "sugar": 5, "salt": 1.6, "minutes": 15, "source": "fish", "allergens": ["fish", "egg", "mustard"], "tags": ["lowGI", "b12", "vitD"], "ingredients": ["1 Dose Thunfisch im eigenen Saft", "1 Ei", "100 g grüne Bohnen", "Salat, Tomaten", "Senf-Olivenöl-Dressing", "1 Scheibe Vollkornbrot"]},
  {"id": "ofen-haehnchen-suesskartoffel", "name": "Ofen-Hähnchen mit Süßkartoffel und grünen Bohnen", "slots": ["lunch", "dinner"], "kcal": 580, "protein": 38, "carbs": 50, "fat": 24, "satFat": 6, "fiber": 9, "sugar": 12, "salt": 1.1, "minutes": 45, "source": "poultry", "allergens": [], "tags": ["potassium", "vitC"], "ingredients": ["1 Hähnchenschenkel ohne Haut", "250 g Süßkartoffel", "150 g grüne Bohnen", "Paprikapulver", "1 TL Olivenöl"]},
  {"id": "shakshuka-bohnen", "name": "Shakshuka mit Bohnen und Vollkornbrot", "slots": ["breakfast", "lunch", "dinner"], "kcal": 470, "protein": 24, "carbs": 48, "fat": 18, "satFat": 4.5, "fiber": 12, "sugar": 12, "salt": 1.6, "minutes": 25, "source": "vegetarian", "allergens": ["egg", "gluten"], "tags": ["vitC", "folate", "lowGI"], "ingredients": ["2 Eier", "Tomaten (Dose)", "Paprika, Zwiebel", "100 g weiße Bohnen", "Kreuzkümmel", "1 Scheibe Vollkornbrot"]},
  {"id": "gerstotto-pilze", "name": "Gerstotto mit Pilzen und Parmesan", "slots": ["lunch", "dinner"], "kcal": 500, "protein": 17, "carbs": 72, "fat": 14, "satFat": 5, "fiber": 12, "sugar": 4, "salt": 1.3, "minutes": 40, "source": "vegetarian", "allergens": ["gluten", "milk", "celery"], "tags": ["lowGI", "wholeGrain"], "ingredients": ["70 g Perlgraupen", "250 g Champignons", "Zwiebel", "Gemüsebrühe", "15 g Parmesan", "Thymian"]},
  {"id": "lachs-spinat-nudeln", "name": "Vollkornnudeln mit Lachs und Spinat", "slots": ["lunch", "dinner"], "kcal": 600, "protein": 36, "carbs": 64, "fat": 21, "satFat": 4, "fiber": 10, "sugar": 4, "salt": 1.1, "minutes": 20, "source": "fish", "allergens": ["fish", "gluten", "milk"], "tags": ["omega3", "vitD", "b12", "ironRich", "folate", "wholeGrain"], "ingredients": ["80 g Vollkornnudeln", "100 g Lachs", "150 g Spinat", "Knoblauch", "50 ml Kochsahne 15 %", "Zitrone"]},
  {"id": "huehnersuppe", "name": "Hühnersuppe mit Gemüse und Vollkornnudeln", "slots": ["lunch", "dinner"], "kcal": 420, "protein": 32, "carbs": 40, "fat": 12, "satFat": 3, "fiber": 6, "sugar": 6, "salt": 2, "minutes": 40, "source": "poultry", "allergens": ["gluten", "celery"], "tags": ["b12", "potassium"], "ingredients": ["120 g Hähnchenbrust", "Möhre, Sellerie, Lauch", "40 g Vollkornnudeln", "Brühe", "Petersilie"]},
  {"id": "falafel-bowl", "name": "Ofen-Falafel-Bowl mit Joghurt-Dip", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 21, "carbs": 62, "fat": 19, "satFat": 4, "fiber": 15, "sugar": 9, "salt": 1.7, "minutes": 35, "source": "vegetarian", "allergens": ["sesame", "milk"], "tags": ["ironRich", "vitC", "lowGI"], "ingredients": ["150 g Kichererbsen (für Falafel)", "Salat, Gurke, Tomate", "Rotkohl", "100 g Joghurt mit Tahin", "Petersilie, Kreuzkümmel"]},
  {"id": "rinderhack-zucchini", "name": "Mageres Rinderhack mit Zucchininudeln und Tomate", "slots": ["lunch", "dinner"], "kcal": 450, "protein": 34, "carbs": 20, "fat": 25, "satFat": 9, "fiber": 6, "sugar": 12, "salt": 1.3, "minutes": 25, "source": "redMeat", "allergens": ["milk"], "tags": ["ironRich", "b12", "lowGI"], "ingredients": ["125 g Rinderhack (mager)", "2 Zucchini", "Tomaten passiert", "Zwiebel, Knoblauch", "10 g Parmesan"]},
  {"id": "schweinefilet-rotkohl", "name": "Schweinefilet mit Rotkohl und Kartoffeln", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 36, "carbs": 52, "fat": 15, "satFat": 4, "fiber": 9, "sugar": 14, "salt": 1.4, "minutes": 35, "source": "pork", "allergens": [], "tags": ["b12", "vitC", "potassium"], "ingredients": ["130 g Schweinefilet", "200 g Rotkohl", "200 g Kartoffeln", "Apfel", "1 TL Rapsöl"]},
  {"id": "tofu-erdnuss", "name": "Tofu mit Erdnusssoße, Brokkoli und Reis", "slots": ["lunch", "dinner"], "kcal": 600, "protein": 28, "carbs": 62, "fat": 26, "satFat": 5, "fiber": 8, "sugar": 9, "salt": 1.7, "minutes": 25, "source": "vegan", "allergens": ["soy", "peanut"], "tags": ["ironRich", "vitC"], "ingredients": ["150 g Tofu", "250 g Brokkoli", "60 g Reis", "20 g Erdnussmus", "Sojasoße, Limette"]},
  {"id": "makrele-rote-bete", "name": "Geräucherte Makrele auf Rote-Bete-Salat mit Vollkornbrot", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 26, "carbs": 36, "fat": 30, "satFat": 6, "fiber": 8, "sugar": 11, "salt": 2.3, "minutes": 15, "source": "fish", "allergens": ["fish", "gluten"], "tags": ["omega3", "vitD", "b12", "highPurine", "folate", "wholeGrain"], "ingredients": ["80 g geräucherte Makrele", "200 g Rote Bete (gekocht)", "Apfel, Meerrettich", "1 Scheibe Vollkornbrot", "Feldsalat"]},
  {"id": "bratkartoffel-gemuese-ei", "name": "Bratkartoffel-Gemüsepfanne mit Spiegelei", "slots": ["lunch", "dinner"], "kcal": 480, "protein": 20, "carbs": 46, "fat": 23, "satFat": 5, "fiber": 7, "sugar": 6, "salt": 1.2, "minutes": 25, "source": "vegetarian", "allergens": ["egg"], "tags": ["potassium", "vitC", "b12"], "ingredients": ["250 g Kartoffeln (vorgekocht)", "Paprika, Zucchini, Zwiebel", "2 Eier", "1 EL Rapsöl"]},
  {"id": "pute-ratatouille", "name": "Putenschnitzel mit Ratatouille und Hirse", "slots": ["lunch", "dinner"], "kcal": 500, "protein": 40, "carbs": 50, "fat": 14, "satFat": 2.5, "fiber": 8, "sugar": 10, "salt": 1.1, "minutes": 35, "source": "poultry", "allergens": [], "tags": ["vitC", "b12"], "ingredients": ["130 g Putenschnitzel", "Aubergine, Zucchini, Paprika, Tomate", "60 g Hirse", "1 EL Olivenöl", "Kräuter der Provence"]},
  {"id": "quinoa-bohnen-salat", "name": "Quinoa-Salat mit schwarzen Bohnen, Mais und Avocado", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 19, "carbs": 62, "fat": 21, "satFat": 3, "fiber": 16, "sugar": 6, "salt": 0.9, "minutes": 20, "source": "vegan", "allergens": [], "tags": ["lowGI", "folate", "potassium", "vitC"], "ingredients": ["60 g Quinoa", "120 g schwarze Bohnen", "80 g Mais", "½ Avocado", "Limette, Koriander", "Paprika"]},
  {"id": "linseneintopf", "name": "Linseneintopf mit Möhren (ohne Wurst)", "slots": ["lunch", "dinner"], "kcal": 450, "protein": 24, "carbs": 66, "fat": 8, "satFat": 1, "fiber": 16, "sugar": 9, "salt": 1.6, "minutes": 40, "source": "vegan", "allergens": ["celery"], "tags": ["ironRich", "lowGI", "folate", "potassium"], "ingredients": ["90 g Tellerlinsen", "Möhren, Sellerie, Kartoffel", "Zwiebel", "Gemüsebrühe", "Essig, Majoran"]},
  {"id": "garnelen-pfanne", "name": "Garnelen-Gemüse-Pfanne mit Vollkornreis", "slots": ["lunch", "dinner"], "kcal": 480, "protein": 32, "carbs": 58, "fat": 12, "satFat": 2, "fiber": 6, "sugar": 7, "salt": 1.6, "minutes": 20, "source": "fish", "allergens": ["shellfish"], "tags": ["b12", "vitC", "wholeGrain"], "ingredients": ["150 g Garnelen", "Zuckerschoten, Paprika, Frühlingszwiebel", "60 g Vollkornreis", "Knoblauch, Chili", "1 TL Rapsöl"]},
  {"id": "blumenkohl-curry", "name": "Blumenkohl-Kichererbsen-Curry", "slots": ["lunch", "dinner"], "kcal": 440, "protein": 17, "carbs": 52, "fat": 18, "satFat": 6, "fiber": 14, "sugar": 11, "salt": 1.3, "minutes": 30, "source": "vegan", "allergens": [], "tags": ["vitC", "lowGI", "folate"], "ingredients": ["300 g Blumenkohl", "120 g Kichererbsen", "100 ml Kokosmilch light", "Tomaten", "Currypulver", "Koriander"]},
  {"id": "seelachs-gemuesereis", "name": "Seelachs mit Gemüsereis", "slots": ["lunch", "dinner"], "kcal": 460, "protein": 34, "carbs": 54, "fat": 11, "satFat": 1.5, "fiber": 5, "sugar": 5, "salt": 1, "minutes": 25, "source": "fish", "allergens": ["fish"], "tags": ["b12", "vitC"], "ingredients": ["150 g Seelachsfilet", "60 g Reis", "Erbsen, Möhre, Paprika", "Zitrone", "1 TL Rapsöl"]},
  {"id": "kartoffel-auflauf", "name": "Kartoffel-Gemüse-Auflauf mit wenig Käse", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 22, "carbs": 56, "fat": 22, "satFat": 11, "fiber": 8, "sugar": 9, "salt": 1.4, "minutes": 50, "source": "vegetarian", "allergens": ["milk", "egg"], "tags": ["potassium"], "ingredients": ["250 g Kartoffeln", "Brokkoli, Möhre", "1 Ei, 100 ml Milch", "30 g Bergkäse"]},
  {"id": "haehnchen-salat-joghurt", "name": "Hähnchensalat mit Joghurtdressing und Vollkornbrot", "slots": ["lunch", "dinner"], "kcal": 450, "protein": 38, "carbs": 36, "fat": 16, "satFat": 3.5, "fiber": 7, "sugar": 7, "salt": 1.5, "minutes": 20, "source": "poultry", "allergens": ["milk", "gluten"], "tags": ["vitC", "wholeGrain"], "ingredients": ["120 g Hähnchenbrust", "Blattsalat, Gurke, Tomate, Paprika", "100 g Joghurt", "1 Scheibe Vollkornbrot", "1 TL Olivenöl"]},
  {"id": "tempeh-bowl", "name": "Tempeh-Gemüse-Bowl mit Hirse", "slots": ["lunch", "dinner"], "kcal": 520, "protein": 28, "carbs": 56, "fat": 20, "satFat": 3, "fiber": 12, "sugar": 7, "salt": 1.2, "minutes": 25, "source": "vegan", "allergens": ["soy"], "tags": ["ironRich", "vitC", "lowGI"], "ingredients": ["120 g Tempeh", "60 g Hirse", "Grünkohl oder Spinat", "Möhre, Rotkohl", "Sojasoße, Sesamöl"]},
  {"id": "gemuese-omelett-salat", "name": "Kräuter-Omelett mit großem Salat", "slots": ["dinner"], "kcal": 400, "protein": 24, "carbs": 14, "fat": 27, "satFat": 7, "fiber": 6, "sugar": 7, "salt": 1.2, "minutes": 15, "source": "vegetarian", "allergens": ["egg"], "tags": ["lowGI", "b12", "vitD", "folate"], "ingredients": ["3 Eier", "Kräuter", "Blattsalat, Tomate, Gurke", "1 EL Olivenöl", "Essig"]},
  {"id": "linsen-suppe-kokos", "name": "Möhren-Linsen-Suppe mit Ingwer", "slots": ["lunch", "dinner"], "kcal": 400, "protein": 18, "carbs": 56, "fat": 11, "satFat": 4, "fiber": 12, "sugar": 12, "salt": 1.4, "minutes": 30, "source": "vegan", "allergens": [], "tags": ["lowGI", "ironRich", "potassium"], "ingredients": ["60 g rote Linsen", "300 g Möhren", "Ingwer", "50 ml Kokosmilch light", "Gemüsebrühe", "1 Scheibe Vollkornbrot"]},
  {"id": "sardinen-tomate-brot", "name": "Sardinen in Tomate mit Vollkornbrot und Salat", "slots": ["lunch", "dinner"], "kcal": 460, "protein": 28, "carbs": 36, "fat": 22, "satFat": 5, "fiber": 7, "sugar": 6, "salt": 2, "minutes": 10, "source": "fish", "allergens": ["fish", "gluten"], "tags": ["omega3", "vitD", "b12", "highPurine", "wholeGrain"], "ingredients": ["1 Dose Sardinen in Tomate", "2 Scheiben Vollkornbrot", "Salat, Zwiebel", "Zitrone"]},
  {"id": "apfel-mandeln", "name": "Apfel mit einer Handvoll Mandeln", "slots": ["snack"], "kcal": 210, "protein": 6, "carbs": 22, "fat": 12, "satFat": 1, "fiber": 6, "sugar": 17, "salt": 0, "minutes": 1, "source": "vegan", "allergens": ["nuts"], "tags": ["lowGI"], "ingredients": ["1 Apfel", "20 g Mandeln"]},
  {"id": "skyr-beeren", "name": "Skyr mit Beeren", "slots": ["snack", "breakfast"], "kcal": 170, "protein": 20, "carbs": 18, "fat": 1, "satFat": 0.5, "fiber": 3, "sugar": 14, "salt": 0.2, "minutes": 2, "source": "vegetarian", "allergens": ["milk"], "tags": ["vitC"], "ingredients": ["150 g Skyr", "100 g Beeren"]},
  {"id": "gemuese-hummus", "name": "Gemüsesticks mit Hummus", "slots": ["snack"], "kcal": 190, "protein": 7, "carbs": 18, "fat": 10, "satFat": 1.3, "fiber": 7, "sugar": 6, "salt": 0.7, "minutes": 5, "source": "vegan", "allergens": ["sesame"], "tags": ["vitC", "lowGI"], "ingredients": ["Möhre, Paprika, Gurke", "50 g Hummus"]},
  {"id": "walnuss-schokolade", "name": "Walnüsse und zwei Stück Zartbitterschokolade (85 %)", "slots": ["snack"], "kcal": 240, "protein": 5, "carbs": 8, "fat": 21, "satFat": 5, "fiber": 3, "sugar": 4, "salt": 0, "minutes": 1, "source": "vegan", "allergens": ["nuts"], "tags": ["omega3", "lowGI"], "ingredients": ["20 g Walnüsse", "15 g Zartbitterschokolade 85 %"]},
  {"id": "gekochte-eier", "name": "Zwei gekochte Eier mit Tomate", "slots": ["snack"], "kcal": 180, "protein": 14, "carbs": 4, "fat": 11, "satFat": 3.5, "fiber": 1, "sugar": 3, "salt": 0.4, "minutes": 10, "source": "vegetarian", "allergens": ["egg"], "tags": ["b12", "vitD", "lowGI"], "ingredients": ["2 Eier", "1 Tomate", "Pfeffer"]},
  {"id": "kefir-leinsamen", "name": "Kefir mit Leinsamen", "slots": ["snack"], "kcal": 170, "protein": 9, "carbs": 13, "fat": 9, "satFat": 2.5, "fiber": 3, "sugar": 12, "salt": 0.3, "minutes": 1, "source": "vegetarian", "allergens": ["milk"], "tags": ["omega3"], "ingredients": ["250 ml Kefir", "1 EL geschrotete Leinsamen"]},
  {"id": "edamame", "name": "Edamame mit etwas Meersalz", "slots": ["snack"], "kcal": 190, "protein": 17, "carbs": 9, "fat": 9, "satFat": 1, "fiber": 8, "sugar": 3, "salt": 0.8, "minutes": 6, "source": "vegan", "allergens": ["soy"], "tags": ["folate", "lowGI"], "ingredients": ["150 g Edamame (TK, in Schote)", "Meersalz"]},
  {"id": "knaecke-frischkaese", "name": "Vollkorn-Knäckebrot mit Frischkäse und Radieschen", "slots": ["snack"], "kcal": 200, "protein": 9, "carbs": 24, "fat": 7, "satFat": 4, "fiber": 5, "sugar": 3, "salt": 0.9, "minutes": 3, "source": "vegetarian", "allergens": ["gluten", "milk"], "tags": ["wholeGrain"], "ingredients": ["2 Scheiben Vollkorn-Knäckebrot", "40 g Frischkäse light", "Radieschen"]},
  {"id": "banane-erdnussmus", "name": "Banane mit Erdnussmus", "slots": ["snack"], "kcal": 230, "protein": 6, "carbs": 30, "fat": 10, "satFat": 2, "fiber": 4, "sugar": 17, "salt": 0, "minutes": 1, "source": "vegan", "allergens": ["peanut"], "tags": ["potassium"], "ingredients": ["1 Banane", "15 g Erdnussmus"]},
  {"id": "huettenkaese-gurke", "name": "Hüttenkäse mit Gurke und Pfeffer", "slots": ["snack"], "kcal": 150, "protein": 18, "carbs": 6, "fat": 5, "satFat": 3, "fiber": 1, "sugar": 5, "salt": 0.8, "minutes": 2, "source": "vegetarian", "allergens": ["milk"], "tags": ["lowGI"], "ingredients": ["150 g Hüttenkäse", "½ Gurke"]},
];

export const searchText = (r) => `${r.name} ${r.ingredients.join(' ')}`.toLowerCase();
export function fits(r, diet) {
  if (diet === 'vegan') return r.source === 'vegan';
  if (diet === 'vegetarian') return r.source === 'vegan' || r.source === 'vegetarian';
  if (diet === 'pescetarian') return ['vegan', 'vegetarian', 'fish'].includes(r.source);
  return true;
}

const ALLERGEN_LABEL = {
  gluten: 'Gluten', milk: 'Milch/Laktose', egg: 'Ei', nuts: 'Schalenfrüchte (Nüsse)', peanut: 'Erdnuss', fish: 'Fisch',
  shellfish: 'Krebstiere/Muscheln', soy: 'Soja', celery: 'Sellerie', mustard: 'Senf', sesame: 'Sesam', pork: 'Schwein (kein Allergen, aber oft gemieden)',
};
const CONDITION_LABEL = {
  reflux: 'Reflux (Sodbrennen)', gastritis: 'Gastritis', diverticulosis: 'Divertikulose', fattyLiver: 'Fettleber', sleepApnea: 'Schlafapnoe',
  atrialFibrillation: 'Vorhofflimmern', hypertension: 'Bluthochdruck', gout: 'Gicht', kidneyDisease: 'Nierenerkrankung', diabetes: 'Diabetes',
  hypercholesterolemia: 'Erhöhtes Cholesterin',
};
const DIET_LABEL = { omnivore: 'Alles', flexitarian: 'Wenig Fleisch', pescetarian: 'Fisch, kein Fleisch', vegetarian: 'Vegetarisch', vegan: 'Vegan' };

/** Gen-Profil (wie DNAPlan.GeneProfile) aus DNA-Genotypen; nur die Felder, die der Essensplan braucht. */
export function genesFrom(findings) {
  const c = (rs) => {
    const f = (findings || []).find((x) => x.rs === rs);
    return f && fin(f.copies) ? f.copies : null;
  };
  const lct = c('rs4988235');
  return {
    hasData: (findings || []).some((f) => fin(f.copies)),
    diabetesCopies: c('rs7903146'),
    apoa5Copies: c('rs662799'),
    ironOverload: c('rs1800562') === 2,
    vitDLowCopies: c('rs2282679'),
    mthfrTT: c('rs1801133') === 2,
    lactose: lct === null ? 'unknown' : lct >= 1 ? 'tolerant' : 'maybeIntolerant',
    omega3Conversion: c('rs174537'),
  };
}
const NO_GENES = { hasData: false, diabetesCopies: null, apoa5Copies: null, ironOverload: false, vitDLowCopies: null, mthfrTT: false, lactose: 'unknown', omega3Conversion: null };

export function bmi(w, h) {
  if (!(w > 0) || !(h > 50)) return null;
  return w / (h / 100) ** 2;
}
export function energy(w, h, age, sex, pal) {
  if (!(w > 0) || !(h > 50) || !(age > 0)) return null;
  const base = 10 * w + 6.25 * h - 5 * age;
  const bmr = sex === 'male' ? base + 5 : sex === 'female' ? base - 161 : base - 78;
  return { bmr, tdee: bmr * pal };
}

/**
 * ctx: {profile, labs:{key: LabEntry} (neuester je Schlüssel), genes, weightKg, heightCm, age, pal, strainToday, systolic}
 */
export function focus(ctx) {
  const out = [];
  const p = ctx.profile;
  const g = ctx.genes || NO_GENES;
  const goal = (k) => (p.goals || []).includes(k);
  const lab = (k) => ctx.labs[k] || null;
  const txt = (e) => `${L.displayName(e)} ${L.valueText(e)} ${L.displayUnit(e)}`.trim();
  const add = (kind, because, action, doctorHint = null) => out.push({ kind, because, action, doctorHint });

  const a1c = lab('hba1c');
  const glu = lab('glucose');
  if (a1c && a1c.value >= 5.7) {
    const diabetic = a1c.value >= 6.5;
    add('sugar', `${txt(a1c)} (${diabetic ? 'im Diabetes-Bereich' : 'Prädiabetes-Bereich 5,7–6,4'})`, 'Wenig Zucker und Weißmehl, viele Ballaststoffe, Hülsenfrüchte und Vollkorn.', diabetic ? 'HbA1c ≥ 6,5 %: bitte ärztlich abklären lassen.' : 'Prädiabetes: Verlauf mit dem Hausarzt besprechen.');
  } else if (glu && glu.value >= 100) {
    add('sugar', `${txt(glu)} (nüchtern ≥ 100)`, 'Wenig Zucker, mehr Ballaststoffe.', glu.value >= 126 ? 'Nüchternzucker ≥ 126 mg/dl: ärztlich abklären.' : null);
  } else if (goal('bloodSugar') || (g.diabetesCopies ?? 0) >= 1) {
    add('sugar', goal('bloodSugar') ? 'Ziel „Blutzucker senken“' : 'Gen-Hinweis TCF7L2 (Diabetes-Neigung)', 'Bevorzugt Gerichte mit niedriger glykämischer Last.');
  }
  const ldl = lab('ldl') || lab('nonhdl');
  const chol = lab('chol');
  const apob = lab('apob');
  const ldlStatus = ldl ? L.status(ldl) : null;
  if (ldl && (ldlStatus === 'high' || ldlStatus === 'borderline' || (ldl.key === 'ldl' && ldl.value >= 116))) {
    add('ldl', txt(ldl), 'Wenig gesättigte Fette (Butter, Wurst, Käse), mehr Hafer, Hülsenfrüchte, Nüsse, Fisch.', ldl.value >= 190 ? 'LDL ≥ 190 mg/dl: ärztlich abklären (familiäre Ursache?).' : null);
  } else if (chol && chol.value > 200) add('ldl', txt(chol), 'Weniger gesättigte Fette, mehr Ballaststoffe.');
  else if (apob && apob.value >= 100) add('ldl', txt(apob), 'Weniger gesättigte Fette, mehr Ballaststoffe.');
  else if (goal('cholesterol')) add('ldl', 'Ziel „Cholesterin senken“', 'Wenig gesättigte Fette.');
  const tg = lab('tg');
  if (tg && tg.value >= 150) add('triglycerides', txt(tg), 'Wenig Zucker und Alkohol, mehr Omega-3 (fetter Fisch, Leinöl, Walnüsse).', tg.value >= 500 ? 'Triglyceride ≥ 500: ärztlich abklären.' : null);
  else if ((g.apoa5Copies ?? 0) >= 1) add('triglycerides', 'Gen-Hinweis APOA5 (Triglyceride empfindlich)', 'Zucker sparsam.');
  const hdl = lab('hdl');
  if (hdl && hdl.value < 40) add('hdl', txt(hdl), 'Omega-3-reiche Gerichte; HDL steigt vor allem durch Bewegung.');
  const uric = lab('harnsaeure');
  if (uric && uric.value >= 7) add('uricAcid', txt(uric), 'Wenig purinreiche Lebensmittel (Hering, Makrele, Sardinen, rotes Fleisch), keine Süßgetränke.', uric.value >= 9 ? 'Harnsäure ≥ 9 mg/dl: ärztlich besprechen.' : null);
  const liverHigh = ['alt', 'ast', 'ggt'].map(lab).filter((e) => e && L.status(e) === 'high');
  if (liverHigh.length || goal('liver')) {
    add('liver', liverHigh.length ? liverHigh.map(txt).join(', ') : 'Ziel „Leber entlasten“', 'Wenig Zucker und gesättigte Fette, viel Gemüse und Vollkorn, kein Alkohol.', liverHigh.length ? 'Erhöhte Leberwerte: Ursache ärztlich klären lassen.' : null);
  }
  const egfr = lab('egfr');
  const krea = lab('krea');
  if (egfr && egfr.value < 60) add('kidney', txt(egfr), 'Wenig Salz, Eiweiß in normalen Mengen (keine Eiweiß-Extras).', 'eGFR < 60: Ernährung bei Nierenschwäche mit Arzt/Ernährungsberatung abstimmen (z. B. Kalium, Phosphat).');
  else if (krea && L.status(krea) === 'high') add('kidney', txt(krea), 'Wenig Salz, keine Eiweiß-Extras.', 'Erhöhtes Kreatinin ärztlich einordnen lassen.');
  else if (goal('kidney')) add('kidney', 'Ziel „Niere schonen“', 'Wenig Salz.');
  const ferritin = lab('ferritin');
  const hb = lab('hb');
  const tsat = lab('tsat');
  if (ferritin && ferritin.value < 30) add('ironLow', txt(ferritin), 'Eisenreiche Gerichte (Linsen, Spinat, mageres Fleisch) mit Vitamin C.', hb && L.status(hb) === 'low' ? 'Ferritin und Hämoglobin niedrig: Ursache ärztlich klären.' : null);
  else if (hb && L.status(hb) === 'low') add('ironLow', txt(hb), 'Eisenreiche Gerichte mit Vitamin C.', 'Niedriges Hämoglobin ärztlich abklären.');
  else if ((ferritin && ferritin.value > 300) || (tsat && tsat.value > 45) || g.ironOverload) {
    add('ironHigh', ferritin ? txt(ferritin) : tsat ? txt(tsat) : 'Gen-Hinweis HFE (Eisenspeicher)', 'Eisenreiche Gerichte (rotes Fleisch) seltener.', g.ironOverload || (ferritin?.value ?? 0) > 500 ? 'Eisenspeicher ärztlich abklären (Hämochromatose?).' : null);
  }
  const vitd = lab('vitd');
  if (vitd && vitd.value < 30) add('vitaminD', txt(vitd), 'Fetter Fisch und Eier; Essen allein reicht selten – Ergänzung mit Arzt besprechen.', vitd.value < 20 ? 'Vitamin D < 20 ng/ml: Ergänzung ärztlich besprechen.' : null);
  else if ((g.vitDLowCopies ?? 0) >= 2) add('vitaminD', 'Gen-Hinweis GC (niedrigere Vitamin-D-Spiegel)', 'Vitamin-D-reiche Gerichte bevorzugt.');
  const b12 = lab('b12');
  const holo = lab('holotc');
  if (b12 && b12.value < 300) add('b12', txt(b12), 'B12-reiche Gerichte (Fisch, Eier, Milchprodukte).', b12.value < 200 ? 'B12 < 200 pg/ml: ärztlich abklären.' : null);
  else if (holo && holo.value < 50) add('b12', txt(holo), 'B12-reiche Gerichte.');
  else if (p.diet === 'vegan') add('b12', 'vegane Ernährung', 'B12 kommt vegan praktisch nur aus Ergänzung – mit Arzt besprechen.');
  const folat = lab('folat');
  if (folat && folat.value < 5.4) add('folate', txt(folat), 'Folatreich: Blattgemüse, Hülsenfrüchte.');
  else if (g.mthfrTT) add('folate', 'Gen-Hinweis MTHFR (TT)', 'Folatreiche Gerichte bevorzugt.');
  if (fin(ctx.systolic) && ctx.systolic >= 130) add('bloodPressure', `Blutdruck ${de(ctx.systolic, 0)} mmHg systolisch`, 'Wenig Salz, kaliumreiches Gemüse und Hülsenfrüchte.', ctx.systolic >= 140 ? 'Blutdruck ≥ 140: mehrfach messen und ärztlich besprechen.' : null);
  else if (goal('bloodPressure')) add('bloodPressure', 'Ziel „Blutdruck senken“', 'Wenig Salz.');
  const b = bmi(ctx.weightKg, ctx.heightCm);
  if (goal('loseWeight') || (b ?? 0) >= 27) add('weightLoss', goal('loseWeight') ? 'Ziel „Abnehmen“' : `BMI ${de(b, 1)}`, 'Etwa 400 kcal unter dem Bedarf, viel Eiweiß und Ballaststoffe für die Sättigung.');
  if (goal('buildMuscle')) add('muscle', 'Ziel „Muskeln aufbauen“', 'Eiweißreich (≈ 1,6 g/kg/Tag), leichter Überschuss.');
  if (g.lactose === 'maybeIntolerant' && !(p.avoid || []).includes('milk')) add('lactose', 'Gen-Hinweis LCT (Laktose evtl. schlechter verträglich)', 'Milchgerichte seltener (laktosefreie Varianten gehen).');
  if ((g.omega3Conversion ?? 0) >= 1) add('omega3Gene', 'Gen-Hinweis FADS1 (wandelt pflanzliches Omega-3 schlechter um)', 'Fisch-Omega-3 bevorzugt.');
  // Erkrankungen aus dem Profil (feste Felder).
  const has = new Set(out.map((f) => f.kind));
  const c = new Set(p.conditions || []);
  if (c.has('reflux') || c.has('gastritis')) {
    add('reflux', ['reflux', 'gastritis'].filter((x) => c.has(x)).map((x) => CONDITION_LABEL[x]).join(', '), 'Kleines, mildes, fettarmes Abendessen mindestens 3 h vor dem Schlafen; Hauptmahlzeit mittags. Wenig Scharfes, Saures, Frittiertes, Kaffee und Alkohol.');
  }
  if (c.has('diverticulosis')) add('diverticulosis', CONDITION_LABEL.diverticulosis, 'Ballaststoffreich (Vollkorn, Gemüse, Hülsenfrüchte), langsam steigern und viel trinken. Nüsse und Samen sind nach heutigem Stand erlaubt.', 'Bei akuten Bauchschmerzen/Fieber (Divertikulitis) gilt anderes Essen – ärztlich klären.');
  if (c.has('fattyLiver') && !has.has('liver')) add('liver', CONDITION_LABEL.fattyLiver, 'Wenig Zucker und gesättigte Fette, viel Gemüse und Vollkorn, kein Alkohol.');
  if (c.has('hypertension') && !has.has('bloodPressure')) add('bloodPressure', CONDITION_LABEL.hypertension, 'Wenig Salz, kaliumreiches Gemüse und Hülsenfrüchte.');
  if (c.has('gout') && !has.has('uricAcid')) add('uricAcid', CONDITION_LABEL.gout, 'Keine purinreichen Gerichte, keine Süßgetränke, wenig Alkohol.');
  if (c.has('kidneyDisease') && !has.has('kidney')) add('kidney', CONDITION_LABEL.kidneyDisease, 'Wenig Salz, keine Eiweiß-Extras.', 'Ernährung bei Nierenerkrankung mit Arzt/Ernährungsberatung abstimmen (Kalium, Phosphat).');
  if (c.has('diabetes') && !has.has('sugar')) add('sugar', CONDITION_LABEL.diabetes, 'Wenig Zucker und Weißmehl, viele Ballaststoffe.', 'Bei Diabetes-Medikamenten (v. a. Insulin, Sulfonylharnstoffe) Kohlenhydrat-Änderungen mit dem Arzt abstimmen.');
  if (c.has('hypercholesterolemia') && !has.has('ldl')) add('ldl', CONDITION_LABEL.hypercholesterolemia, 'Wenig gesättigte Fette (Butter, Wurst, Käse), mehr Hafer, Hülsenfrüchte, Nüsse, Fisch – auch wenn das LDL unter Medikamenten schon gut ist.');
  if (c.has('atrialFibrillation')) add('atrialFibrillation', CONDITION_LABEL.atrialFibrillation, 'Alkohol meiden, Koffein mäßig. Bei Gerinnungshemmern (z. B. Marcumar) Vitamin-K-Menge gleichmäßig halten.');
  if (c.has('sleepApnea')) add('sleepApnea', CONDITION_LABEL.sleepApnea, 'Abends leicht und ohne Alkohol; Gewicht senken wirkt auf die Atemaussetzer.', 'Therapie (z. B. CPAP, Schiene, Seitenlage) mit der Schlafmedizin besprechen.');
  return out;
}

/** Anteil je Mahlzeit; bei Reflux/Gastritis oder Schlafapnoe wandert Energie vom Abend zum Mittag. */
export function shares(kinds) {
  const out = { ...SLOT_SHARE };
  if (kinds.has('reflux') || kinds.has('sleepApnea')) {
    out.dinner = 0.22;
    out.lunch = 0.43;
  }
  return out;
}

export function targetKcal(ctx, focusList) {
  const note = [];
  let kcal;
  const e = fin(ctx.weightKg) && fin(ctx.heightCm) && Number.isInteger(ctx.age) ? energy(ctx.weightKg, ctx.heightCm, ctx.age, ctx.profile.sex, ctx.pal) : null;
  if (e) {
    kcal = e.tdee;
    note.push(`Bedarf ≈ ${de(e.tdee, 0)} kcal (Mifflin-St Jeor × ${de(ctx.pal, 2)})`);
  } else {
    kcal = ctx.profile.sex === 'female' ? 2000 : 2400;
    note.push(`Ohne Größe/Gewicht/Alter: Richtwert ${de(kcal, 0)} kcal`);
  }
  if (focusList.some((f) => f.kind === 'weightLoss')) {
    kcal -= 400;
    note.push('−400 kcal zum Abnehmen');
  } else if (focusList.some((f) => f.kind === 'muscle')) {
    kcal += 250;
    note.push('+250 kcal für Muskelaufbau');
  }
  if (fin(ctx.strainToday)) {
    if (ctx.strainToday >= 14) {
      kcal += 300;
      note.push(`+300 kcal: harter Trainingstag (Belastung ${de(ctx.strainToday, 1)})`);
    } else if (ctx.strainToday >= 10) {
      kcal += 150;
      note.push('+150 kcal: Trainingstag');
    }
  }
  return { kcal: Math.max(kcal, ctx.profile.sex === 'female' ? 1400 : 1600), note: note.join(' · ') };
}

export function words(text) {
  return String(text || '')
    .toLowerCase()
    .split(/[,;\n/]/)
    .map((w) => w.trim())
    .filter((w) => w.length >= 3);
}

export function score(r, slot, kinds, focusList, likes, ctx) {
  let s = 0;
  const reasons = [];
  const because = (k) => focusList.find((f) => f.kind === k)?.because || '';
  const main = slot === 'lunch' || slot === 'dinner';
  const g0 = (v) => de(v, 0);
  const tag = (t) => r.tags.includes(t);
  s += Math.min(r.fiber, 15) / 5;
  if (tag('wholeGrain')) s += 0.3;
  s -= Math.max(0, r.sugar - 15) / 10;
  s -= Math.max(0, r.salt - 2) * 0.5;
  s -= Math.max(0, r.satFat - 6) / 4;
  if (kinds.has('sugar')) {
    let d = 0;
    if (tag('lowGI')) d += 1.5;
    d += Math.min(r.fiber, 15) / 6;
    d -= Math.max(0, r.sugar - 10) / 4;
    d -= Math.max(0, r.carbs - (main ? 65 : 50)) / 15;
    s += d;
    if (d > 1.5) reasons.push(`weil ${because('sugar')}: ${g0(r.sugar)} g Zucker, ${g0(r.fiber)} g Ballaststoffe${tag('lowGI') ? ', niedrige glykämische Last' : ''}`);
  }
  if (kinds.has('ldl')) {
    let d = r.satFat <= 3 ? 1.2 : r.satFat <= 5 ? 0.4 : -(r.satFat - 5) / 2;
    if (r.fiber >= 8) d += 0.6;
    if (tag('omega3')) d += 0.4;
    if (r.source === 'redMeat' || r.source === 'pork') d -= 0.8;
    s += d;
    if (d > 1.2) reasons.push(`weil ${because('ldl')}: nur ${de(r.satFat, 1)} g gesättigte Fette, ${g0(r.fiber)} g Ballaststoffe`);
  }
  if (kinds.has('triglycerides')) {
    let d = 0;
    if (tag('omega3')) d += 1.2;
    d -= Math.max(0, r.sugar - 10) / 4;
    s += d;
    if (d > 1) reasons.push(`weil ${because('triglycerides')}: Omega-3, wenig Zucker`);
  }
  if (kinds.has('hdl') && tag('omega3')) s += 0.5;
  if (kinds.has('uricAcid')) {
    if (tag('highPurine')) s -= 3;
    else if (r.source === 'redMeat' || r.source === 'pork' || r.allergens.includes('shellfish')) s -= 1;
    else if (r.source === 'vegetarian' || r.source === 'vegan') {
      s += 0.6;
      if (main) reasons.push(`weil ${because('uricAcid')}: purinarm (kein Fleisch/Fisch)`);
    }
  }
  if (kinds.has('liver')) {
    let d = 0;
    d -= Math.max(0, r.sugar - 10) / 5;
    d -= Math.max(0, r.satFat - 5) / 3;
    if (r.fiber >= 8) d += 0.5;
    s += d;
    if (d > 0.4 && main) reasons.push(`weil ${because('liver')}: wenig Zucker und gesättigte Fette`);
  }
  if (kinds.has('kidney')) {
    s -= Math.max(0, r.salt - 1.2) * 1.5;
    s -= Math.max(0, r.protein - 35) / 8;
    if (r.salt <= 1.2 && main) {
      reasons.push(`weil ${because('kidney')}: nur ${de(r.salt, 1)} g Salz`);
      s += 0.3;
    }
  }
  if (kinds.has('ironLow') && tag('ironRich')) {
    s += tag('vitC') ? 1.6 : 1.0;
    reasons.push(`weil ${because('ironLow')}: eisenreich${tag('vitC') ? ' mit Vitamin C (bessere Aufnahme)' : ''}`);
  }
  if (kinds.has('ironHigh') && tag('ironRich') && r.source === 'redMeat') s -= 1.5;
  if (kinds.has('vitaminD') && tag('vitD')) {
    s += 1.0;
    reasons.push(`weil ${because('vitaminD')}: enthält Vitamin D`);
  }
  if (kinds.has('b12') && tag('b12')) {
    s += 0.8;
    reasons.push(`weil ${because('b12')}: enthält B12`);
  }
  if (kinds.has('folate') && tag('folate')) {
    s += 0.7;
    reasons.push(`weil ${because('folate')}: folatreich`);
  }
  if (kinds.has('bloodPressure')) {
    s -= Math.max(0, r.salt - 1.2) * 1.2;
    if (tag('potassium')) s += 0.5;
    if (r.salt <= 1.2 && tag('potassium') && main) reasons.push(`weil ${because('bloodPressure')}: wenig Salz, viel Kalium`);
  }
  if (kinds.has('weightLoss')) {
    const density = (r.protein / Math.max(r.kcal, 1)) * 100;
    let d = Math.min(density, 9) / 4 + Math.min(r.fiber, 15) / 8;
    if (r.kcal > (main ? 600 : 450)) d -= 0.5;
    s += d;
    if (density >= 6 && main) reasons.push(`weil ${because('weightLoss')}: ${g0(r.protein)} g Eiweiß, ${g0(r.fiber)} g Ballaststoffe machen satt`);
  }
  if (kinds.has('muscle')) {
    s += Math.min(r.protein, 45) / 15;
    if (r.protein >= 30) reasons.push(`weil ${because('muscle')}: ${g0(r.protein)} g Eiweiß`);
  }
  if (kinds.has('lactose') && r.allergens.includes('milk')) s -= 0.8;
  if (kinds.has('omega3Gene') && tag('omega3') && r.source === 'fish') {
    s += 0.8;
    reasons.push(`weil ${because('omega3Gene')}: Fisch-Omega-3`);
  }
  if (kinds.has('reflux')) {
    const text = searchText(r);
    const spicy = ['chili', 'curry', 'scharf', 'meerrettich'].some((w) => text.includes(w));
    const acidic = ['tomate', 'essig', 'zitrone', 'limette'].some((w) => text.includes(w));
    let d = 0;
    if (spicy) d -= slot === 'dinner' ? 3 : 1.2;
    if (acidic) d -= slot === 'dinner' ? 0.8 : 0.3;
    if (slot === 'dinner') {
      d -= Math.max(0, r.fat - 18) / 6;
      d -= Math.max(0, r.kcal - 500) / 150;
    }
    s += d;
    if (slot === 'dinner' && !spicy && !acidic && r.fat <= 18) {
      s += 0.6;
      reasons.push(`weil ${because('reflux')}: leichtes, mildes Abendessen (${g0(r.fat)} g Fett) – mindestens 3 h vor dem Schlafen essen`);
    }
  }
  if (kinds.has('diverticulosis') && main && r.fiber >= 10) {
    s += 0.5;
    reasons.push(`weil ${because('diverticulosis')}: ${g0(r.fiber)} g Ballaststoffe – langsam steigern, viel trinken`);
  }
  if (ctx.profile.diet === 'flexitarian' && (r.source === 'redMeat' || r.source === 'pork')) s -= 1;
  if (fin(ctx.strainToday) && ctx.strainToday >= 14 && main) {
    s += (Math.min(r.carbs, 80) / 80) * 0.6 + (Math.min(r.protein, 40) / 40) * 0.4;
    if (r.carbs >= 55) reasons.push(`Trainingstag: ${g0(r.carbs)} g Kohlenhydrate zum Auffüllen`);
  }
  if (likes.some((w) => searchText(r).includes(w))) {
    s += 1.2;
    reasons.push('passt zu deinen Vorlieben');
  }
  if (!reasons.length) reasons.push(`ausgewogen: ${g0(r.fiber)} g Ballaststoffe, ${g0(r.protein)} g Eiweiß`);
  return { score: s, reasons };
}

/** Tag als Zahl wie in Swift: Sekunden seit 1970 der lokalen Mitternacht / 86400, abgeschnitten. */
export function dayIndex(dayKey) {
  const [y, m, d] = dayKey.split('-').map(Number);
  return Math.trunc(new Date(y, m - 1, d).getTime() / 1000 / 86400);
}

const pad2 = (n) => String(n).padStart(2, '0');
function keyOf(d) {
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}
/** Montag der Woche (lokal) zu einem Tag yyyy-MM-dd. */
export function mondayOf(dayKey) {
  const [y, m, d] = dayKey.split('-').map(Number);
  const date = new Date(y, m - 1, d);
  date.setDate(date.getDate() - ((date.getDay() + 6) % 7));
  return keyOf(date);
}
function addDaysKey(dayKey, n) {
  const [y, m, d] = dayKey.split('-').map(Number);
  return keyOf(new Date(y, m - 1, d + n));
}
/** Schwerpunkte, bei denen Fisch (Omega-3, Vitamin D) etwa 2× pro Woche hilft. */
const FISH_KINDS = ['ldl', 'hdl', 'triglycerides', 'vitaminD', 'omega3Gene'];

/**
 * Abwechslung über die Woche: gestern gegessen −3, in den letzten 3 Tagen −1,5, schon 2× diese Woche −5;
 * etwa 2× Fisch pro Woche, wenn ein passender Schwerpunkt da ist (bei Reflux nur mittags).
 */
function variety(r, slot, dayNo, state, kinds) {
  let d = 0;
  const reasons = [];
  const days = state.uses.get(r.id) || [];
  if (days.includes(dayNo - 1)) d -= 3;
  else if (days.some((x) => dayNo - x <= 3)) d -= 1.5;
  if (days.length >= 2) d -= 5;
  const fishWanted = FISH_KINDS.some((k) => kinds.has(k));
  const fishSlot = kinds.has('reflux') ? slot === 'lunch' : slot === 'lunch' || slot === 'dinner';
  if (fishWanted && fishSlot && r.source === 'fish' && state.fish < 2 && dayNo >= 1 && !state.fishDays.includes(dayNo - 1)) {
    d += 2.5;
    reasons.push('Fisch etwa 2× pro Woche (Omega-3, Vitamin D)');
  }
  return { d, reasons };
}

function planDay(ctx, dayKey, dayNo, state, recipes) {
  const focusList = focus(ctx);
  const target = targetKcal(ctx, focusList);
  const kinds = new Set(focusList.map((f) => f.kind));
  const dislikes = words(ctx.profile.foodDislikes);
  const likes = words(ctx.profile.foodLikes);
  const avoid = new Set(ctx.profile.avoid || []);
  const uricHigh = kinds.has('uricAcid');
  let excluded = 0;
  const allowed = [];
  for (const r of recipes) {
    let ok = fits(r, ctx.profile.diet);
    if (ok && r.allergens.some((a) => avoid.has(a))) ok = false;
    if (ok && avoid.has('pork') && r.source === 'pork') ok = false;
    if (ok && dislikes.some((w) => searchText(r).includes(w))) ok = false;
    if (ok && uricHigh && r.tags.includes('highPurine')) ok = false;
    if (ok) allowed.push(r);
    else excluded++;
  }
  const di = dayIndex(dayKey);
  const used = new Set();
  const meals = [];
  SLOTS.forEach((slot, slotIndex) => {
    const slotKcal = target.kcal * shares(kinds)[slot];
    const scored = allowed
      .filter((r) => r.slots.includes(slot) && !used.has(r.id))
      .map((r) => {
        const base = score(r, slot, kinds, focusList, likes, ctx);
        const v = variety(r, slot, dayNo, state, kinds);
        return { recipe: r, score: base.score + v.d, reasons: [...base.reasons, ...v.reasons] };
      })
      .sort((a, b) => (a.score === b.score ? (a.recipe.id < b.recipe.id ? -1 : 1) : b.score - a.score));
    if (!scored.length) return;
    const best = scored[0].score;
    const pool = [];
    for (const c of scored) if (c.score >= best - 2 && pool.length < 6) pool.push(c);
    const pick = pool[(((di + slotIndex * 3) % pool.length) + pool.length) % pool.length];
    used.add(pick.recipe.id);
    const portion = Math.round(clamp(slotKcal / pick.recipe.kcal, 0.75, 1.5) * 4) / 4;
    meals.push({ slot, recipe: pick.recipe, portion, reasons: pick.reasons, score: pick.score, kcal: pick.recipe.kcal * portion, protein: pick.recipe.protein * portion, carbs: pick.recipe.carbs * portion, fat: pick.recipe.fat * portion, fiber: pick.recipe.fiber * portion });
  });
  for (const m of meals) {
    state.uses.set(m.recipe.id, [...(state.uses.get(m.recipe.id) || []), dayNo]);
    if (m.recipe.source === 'fish') {
      state.fish++;
      state.fishDays.push(dayNo);
    }
  }
  return {
    dayKey, targetKcal: target.kcal, kcalNote: target.note, focus: focusList, meals, excludedCount: excluded,
    totalKcal: meals.reduce((a, m) => a + m.kcal, 0), totalProtein: meals.reduce((a, m) => a + m.protein, 0), totalFiber: meals.reduce((a, m) => a + m.fiber, 0),
  };
}

/** Ganze Woche (Montag bis Sonntag) mit Abwechslung; gleiche Regeln wie MealPlanner.week in der App. */
export function week(ctx, mondayKey, recipes = RECIPES) {
  const state = { uses: new Map(), fish: 0, fishDays: [] };
  const out = [];
  for (let i = 0; i < 7; i++) out.push(planDay(ctx, addDaysKey(mondayKey, i), i, state, recipes));
  return out;
}

/** Plan für einen Tag – Teil des Wochenplans dieser Woche (damit sich Gerichte nicht täglich wiederholen). */
export function plan(ctx, dayKey, recipes = RECIPES) {
  const monday = mondayOf(dayKey);
  const [y1, m1, d1] = monday.split('-').map(Number);
  const [y2, m2, d2] = dayKey.split('-').map(Number);
  const n = Math.round((new Date(y2, m2 - 1, d2) - new Date(y1, m1 - 1, d1)) / 86400000);
  return week(ctx, monday, recipes)[n];
}

/** Text für „Mit KI abwandeln“ (Gemini). */
export function aiPrompt(p, profile) {
  const lines = [`Wandle diesen Tagesplan für ${profile.name} ab: gleiche Ziele, andere Gerichte, alltagstauglich, deutsche Küche, mit Mengen und Nährwerten je Portion.`, `Zielkalorien: ${de(p.targetKcal, 0)} kcal.`];
  if (p.focus.length) {
    lines.push('Schwerpunkte:');
    for (const f of p.focus) lines.push(`- ${f.because} → ${f.action}`);
  }
  if ((profile.avoid || []).length) lines.push(`Meiden (Allergien): ${profile.avoid.map((a) => ALLERGEN_LABEL[a] || a).join(', ')}.`);
  if (profile.allergiesNote) lines.push(`Allergien/Unverträglichkeiten: ${profile.allergiesNote}`);
  lines.push(`Ernährungsform: ${DIET_LABEL[profile.diet] || 'Alles'}.`);
  if (profile.foodLikes) lines.push(`Mag: ${profile.foodLikes}`);
  if (profile.foodDislikes) lines.push(`Mag nicht: ${profile.foodDislikes}`);
  if ((profile.conditions || []).length) lines.push(`Erkrankungen: ${profile.conditions.map((c) => CONDITION_LABEL[c] || c).join(', ')}.`);
  const meds = medicationsText(profile);
  if (meds) lines.push(`Medikamente (nur beachten, nichts daran ändern): ${meds}`);
  lines.push('Bisheriger Plan:');
  for (const m of p.meals) lines.push(`- ${SLOT_LABEL[m.slot]}: ${m.recipe.name}`);
  lines.push('Keine Medikamentenänderungen empfehlen. Kurz begründen, warum jedes Gericht zu den Schwerpunkten passt.');
  return lines.join('\n');
}
