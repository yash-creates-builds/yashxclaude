// What you can train: WHOOP's activity list (Sleep and Nap left out), grouped.
// The first group is logged as exercises with sets; the others as minutes.
export const GYM = 'Gym and strength';
export const ACTIVITIES = {
  'Gym and strength': [
    "Barry's", "Bodybuilding", "Box Fitness", "F45 Training", "Functional Fitness", "HIIT", "Powerlifting", "Strength Trainer", "Weightlifting",
  ],
  'Sport and cardio': [
    "Activity", "Air Travel", "American Football", "Archery", "Assault Bike", "Australian Rules Football", "Babywearing", "Badminton", "Ballet",
    "Barre", "Barre3", "Bartending", "Baseball", "Basketball", "Billiards", "Bouldering", "Bowling", "Boxing", "Breakdancing", "Caddying", "Canoeing",
    "Cheerleading", "Chess", "Circus Arts", "Cleaning", "Coaching", "Commuting", "Cooking", "Cricket", "Cross Country Skiing", "Curling", "Cycling",
    "Dance", "Darts", "Dedicated Parenting", "Disc Golf", "Diving", "DJ", "Dog Walking", "Driving", "Duathlon", "Elliptical", "Fencing",
    "Field Hockey", "Firefighting", "Freediving", "Gaelic Football", "Gaming", "Golf", "Gymnastics", "Hacky Sack", "Hand Cycling", "Handball",
    "High Stress Work", "Hiking", "Horseback Riding", "Hot Dog Challenge", "Hot Yoga", "Hurling/Camogie", "Ice Hockey", "Ice Skating",
    "Inline Skating", "Jet Skiing", "Jiu Jitsu", "Judo", "Jumping Rope", "Kayaking", "Kickball", "Kickboxing", "Kite Boarding", "Lacrosse",
    "Manual Labor", "Martial Arts", "Motocross", "Motor Racing", "Mountain Biking", "Mountaineering", "Muay Thai", "Musical Performance", "Netball",
    "Nordic Walking", "Nursing a Baby", "Obstacle Course Racing", "Operations - Flying", "Operations - Medical", "Operations - Tactical",
    "Operations - Water", "Other", "Paddle Tennis", "Paddleboarding", "Padel", "Paintball", "Parkour", "Pickleball", "Pilates", "Poker", "Polo",
    "Public Speaking", "Pumping", "Race Walking", "Racquetball", "Refereeing", "Reformer Pilates", "Rock Climbing", "Roller Hockey", "Rowing",
    "Rucking", "Rugby", "Running", "Sailing", "Scootering", "Sculpt Yoga", "Skateboarding", "Ski Erg", "Ski Touring", "Skiing", "Skydiving",
    "Snow Shoveling", "Snowboarding", "Snowshoeing", "Soccer", "Softball", "solidcore", "Spikeball", "Spin", "Sport Fishing", "Sprint Training",
    "Squash", "Stadium Steps", "Stage Performance", "Stairmaster", "Stroller Jogging", "Stroller Walking", "Surfing", "Swimming",
    "Table Tennis/Ping Pong", "Taekwondo", "Tennis", "Thrill Ride", "Toddlerwearing", "Track & Field", "Trail Running", "Trampoline", "Triathlon",
    "Ultimate Frisbee", "Unicycling", "Vertical Climber", "Volleyball", "Wakeboarding", "Walking", "Watching Sports", "Water Aerobics", "Water Polo",
    "Water Skiing", "Wheelchair Pushing", "Whoop Labs", "WHOOP Labs - Driving", "Winter Biathlon", "Woodchopping", "Wrestling", "Yard Work/Gardening",
    "Yoga",
  ],
  'Recovery': [
    "Acupuncture", "Air Compression", "Air Compression (Normatec)", "Breathwork", "Bright Light Therapy", "Chiropractor", "Cold Shower",
    "Contrast Therapy", "Cuddling with Child", "Dry Sauna", "Fishing", "Foam Rolling", "Hot Tub", "Ice Bath", "Increase Alertness",
    "Increase Relaxation", "Infrared Sauna", "Knitting", "Massage Therapy", "Meditation", "Non-Sleep Deep Rest", "Other - Recovery",
    "Percussive Massage", "Percussive Massage (Hypervolt)", "Physical Therapy", "Playing with Child", "QiGong", "Red Light Therapy",
    "Restorative Yoga", "Sound Healing", "Steam Room", "Stretching", "Tai Chi", "Vagus Nerve Stimulation", "Warm Bath",
  ],
};
export const isGym = (name) => ACTIVITIES[GYM].includes(name);
