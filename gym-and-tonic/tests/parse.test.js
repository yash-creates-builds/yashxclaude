import test from 'node:test';
import assert from 'node:assert/strict';
import { parseWorkout } from '../src/core/parse.js';

const short = (text, custom) => parseWorkout(text, custom).map((r) => `${r.ex?.name ?? (r.newName ? '+' + r.newName : '?')}: ${r.sets.map((s) => `${s.n ?? '-'}@${s.kg ?? '-'}`).join(' ')}`);
const cases = {
  'bench press 3 sets of 10 at 40 kg': ['Bench press: 10@40 10@40 10@40'],
  'Bench press, 3 sets, 10 reps, 40 kg.': ['Bench press: 10@40 10@40 10@40'],
  'I did three sets of twelve squats with sixty kilos': ['Squat: 12@60 12@60 12@60'],
  'incline dumbbell press 3x12 22.5kg': ['Incline dumbbell press: 12@22.5 12@22.5 12@22.5'],
  'lat pulldown 12 reps 40 kg, 10 reps 45 kg, 8 reps 50 kg': ['Lat pulldown: 12@40 10@45 8@50'],
  'lat pull down 40 kg 12 reps 45 kg 10 reps': ['Lat pulldown: 12@40 10@45'],
  'bicep curls 3 sets 12 10 8 reps 15 kg': ['Bicep curl: 12@15 10@15 8@15'],
  'leg press 3 sets of 10 at 80, 90, 100 kg': ['Leg press: 10@80 10@90 10@100'],
  'pull ups 8 7 6': ['Pull-up: 8@- 7@- 6@-'],
  'pushups 3 sets of 20': ['Push-up: 20@- 20@- 20@-'],
  'bench press 3 10 40': ['Bench press: 10@40 10@40 10@40'],
  'squat 3 into 10 60 kg': ['Squat: 10@60 10@60 10@60'],
  'deadlift 100x5': ['Deadlift: 5@100'],
  'bench press 3 sets of 10 at 40 kg then squats 2 sets of 8 at 60 kg': ['Bench press: 10@40 10@40 10@40', 'Squat: 8@60 8@60'],
  '3 sets of 10 bench press at 40 kg and 3 sets of 12 squats at 60 kg': ['Bench press: 10@40 10@40 10@40', 'Squat: 12@60 12@60 12@60'],
  'shoulder press 2 sets of 10 at 20 kg and 1 set of 8 at 25 kg': ['Shoulder press: 10@20 10@20 8@25'],
  '8 reps at 45': ['?: 8@45'],
  'another set 8 reps 45 kilos': ['?: 8@45'],
  'treadmill 20 minutes': ['Treadmill: 20@-'],
  'ran treadmill for half an hour': null,
  'plank 3 sets of 45 seconds': ['Plank: 45@- 45@- 45@-'],
  'plank 1 minute': ['Plank: 60@-'],
  'bench press': ['Bench press: '],
  'bench press first set 12 reps 40 kg second set 10 reps 45 kg': ['Bench press: 12@40 10@45'],
  'bicep girls 3 sex of 12 at 10 kg': ['Bicep curl: 12@10 12@10 12@10'],
  'landmine twist 3 sets of 15': ['+Landmine twist: 15@- 15@- 15@-'],
  'shouldr pres 3 sets of 10': ['Shoulder press: 10@- 10@- 10@-'],
  'one hundred and twenty kg squat 5 reps': ['Squat: 5@120'],
  'bench press 100 pounds 10 reps': ['Bench press: 10@45.36'],
  'bench press 40 kg': ['Bench press: -@40'],
  'bench press 10 reps 40 kg': ['Bench press: 10@40'],
  'bench press 10 reps with 40': ['Bench press: 10@40'],
  'bench press 4 sets 10 reps twenty two point five kg': ['Bench press: 10@22.5 10@22.5 10@22.5 10@22.5'],
  'one arm dumbbell row 3 sets of 10 at 20 kg': ['Dumbbell row: 10@20 10@20 10@20'],
  'bench press 40 kg 3 sets 10 reps': ['Bench press: 10@40 10@40 10@40'],
  'hello': null, '': [],
};
for (const [text, want] of Object.entries(cases)) {
  if (want) test(text || '(empty)', () => assert.deepEqual(short(text), want));
}
test('a custom exercise is recognised next time', () => {
  assert.deepEqual(short('landmine twists 2 sets of 10', [{ id: 'c1', name: 'Landmine twist', unit: 'reps' }]), ['Landmine twist: 10@- 10@-']);
});
test('silly numbers cannot create thousands of sets', () => assert.ok(parseWorkout('squat 5000 sets of 10')[0].sets.length <= 20));
