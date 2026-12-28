// Everyday foods for adding by hand, without AI. Typical home portions, rounded; recipes vary.
// name, portion, kcal, protein, carbs, fat
export const FOODS = [
  ['Roti', '1, no ghee', 100, 3, 20, 1], ['Paratha, plain', '1', 220, 5, 30, 9], ['Aloo paratha', '1', 290, 6, 42, 11], ['Thepla', '1', 120, 3, 16, 5],
  ['Rice, cooked', '1 bowl, 150 g', 195, 4, 42, 0], ['Khichdi', '1 bowl, 200 g', 210, 7, 34, 5], ['Pulao', '1 bowl, 200 g', 270, 5, 43, 8], ['Chicken biryani', '1 plate, 300 g', 480, 25, 55, 17],
  ['Dal', '1 bowl, 200 g', 180, 10, 24, 5], ['Rajma', '1 bowl, 200 g', 220, 11, 32, 5], ['Chole', '1 bowl, 200 g', 260, 11, 36, 8], ['Sambar', '1 bowl, 200 g', 130, 6, 19, 3],
  ['Mixed sabzi', '1 bowl, 150 g', 140, 3, 14, 8], ['Paneer sabzi', '1 bowl, 150 g', 300, 14, 9, 23], ['Chicken curry', '1 bowl, 200 g', 280, 26, 8, 16], ['Fish curry', '1 bowl, 200 g', 230, 24, 6, 12],
  ['Idli', '1', 60, 2, 12, 0], ['Dosa, plain', '1', 170, 4, 28, 5], ['Masala dosa', '1', 330, 7, 50, 12], ['Upma', '1 bowl, 200 g', 250, 6, 38, 8], ['Poha', '1 bowl, 200 g', 270, 6, 46, 7], ['Dhokla', '2 pieces', 150, 6, 23, 4],
  ['Samosa', '1', 260, 4, 30, 14], ['Vada pav', '1', 300, 7, 42, 12], ['Pav bhaji', '1 plate', 450, 12, 62, 17],
  ['Boiled egg', '1', 75, 6, 1, 5], ['Egg white', '1', 17, 4, 0, 0], ['Omelette', '2 eggs', 190, 13, 1, 15], ['Chicken breast', '100 g cooked', 165, 31, 0, 4], ['Paneer', '100 g', 290, 19, 4, 22], ['Tofu', '100 g', 120, 13, 3, 7], ['Soya chunks', '50 g dry', 172, 26, 16, 0], ['Sprouts', '1 bowl, 100 g', 100, 8, 17, 1],
  ['Whey protein', '1 scoop, 30 g', 120, 24, 3, 2], ['Milk, toned', '1 glass, 250 ml', 145, 8, 12, 7], ['Curd', '1 bowl, 150 g', 95, 5, 7, 5], ['Buttermilk', '1 glass', 40, 2, 4, 2], ['Lassi, sweet', '1 glass', 220, 7, 33, 7], ['Chai with sugar', '1 cup', 75, 2, 11, 3], ['Coffee with milk', '1 cup', 75, 3, 10, 3],
  ['Oats', '40 g dry', 155, 5, 27, 3], ['Bread', '1 slice', 75, 3, 14, 1], ['Peanut butter', '1 tablespoon', 95, 4, 3, 8], ['Almonds', '10', 70, 3, 3, 6], ['Peanuts', '30 g', 170, 8, 5, 15], ['Ghee', '1 teaspoon', 45, 0, 0, 5],
  ['Banana', '1', 105, 1, 27, 0], ['Apple', '1', 95, 0, 25, 0], ['Mango', '1 cup', 100, 1, 25, 1], ['Dates', '3', 70, 1, 18, 0], ['Gulab jamun', '1', 150, 2, 24, 5], ['Soft drink', '1 can, 300 ml', 125, 0, 32, 0],
].map(([name, portion, kcal, p, c, f]) => ({ name, portion, kcal, p, c, f }));
