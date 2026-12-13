// =====================================================
// Hotel Management System — MongoDB Native Document Seed
// Database: hotel_management_nosql
// Collections:
//   1. room_catalog  (8 polymorphic room documents)
//   2. guest_reviews (10,000 semi-structured review documents)
// Auto-runs on fresh Docker startup via /docker-entrypoint-initdb.d/
// =====================================================

db = db.getSiblingDB("hotel_management_nosql");

// 1. Reset collections for idempotent reruns
db.room_catalog.drop();
db.guest_reviews.drop();

// 2. Room Catalog (matches PostgreSQL room_id 1..8 and room_number 101..302)
const rooms = [
  {
    _id: 1,
    room_id: 1,
    room_number: "101",
    room_type: "Single",
    floor_number: 1,
    base_price: 5000,
    descriptions: {
      en: "Quiet single room overlooking the inner courtyard.",
      fr: "Chambre simple calme donnant sur la cour interieure."
    },
    amenities: ["wifi", "air_conditioning", "work_desk", "smart_tv"],
    photos: ["/media/rooms/101_main.jpg", "/media/rooms/101_bath.jpg"],
    seasonal_packages: [
      { season: "winter", discount_pct: 5,  min_nights: 2 },
      { season: "summer", discount_pct: 10, min_nights: 3 }
    ]
  },
  {
    _id: 2,
    room_id: 2,
    room_number: "102",
    room_type: "Single",
    floor_number: 1,
    base_price: 5000,
    descriptions: {
      en: "Bright single room ideal for short business stays.",
      fr: "Chambre simple lumineuse ideale pour les voyages d'affaires."
    },
    amenities: ["wifi", "air_conditioning", "work_desk", "coffee_machine"],
    photos: ["/media/rooms/102_main.jpg"],
    seasonal_packages: [
      { season: "spring", discount_pct: 8, min_nights: 2 }
    ]
  },
  {
    _id: 3,
    room_id: 3,
    room_number: "103",
    room_type: "Single",
    floor_number: 1,
    base_price: 5000,
    descriptions: {
      en: "Step-free accessible single room near the main elevator.",
      fr: "Chambre simple accessible PMR proche de l'ascenseur principal."
    },
    amenities: ["wifi", "air_conditioning", "smart_tv"],
    // Polymorphic attribute: only accessible rooms carry this sub-document
    accessibility: {
      roll_in_shower: true,
      door_width_cm: 95,
      grab_bars: true
    },
    photos: ["/media/rooms/103_main.jpg"],
    seasonal_packages: [
      { season: "summer", discount_pct: 12, min_nights: 2 }
    ]
  },
  {
    _id: 4,
    room_id: 4,
    room_number: "201",
    room_type: "Double",
    floor_number: 2,
    base_price: 8000,
    descriptions: {
      en: "Spacious double room with queen bed and city balcony.",
      fr: "Chambre double spacieuse avec lit queen et balcon sur la ville."
    },
    amenities: ["wifi", "air_conditioning", "balcony", "minibar", "smart_tv"],
    photos: ["/media/rooms/201_main.jpg", "/media/rooms/201_balcony.jpg"],
    seasonal_packages: [
      { season: "summer", discount_pct: 15, min_nights: 4 },
      { season: "autumn", discount_pct: 10, min_nights: 2 }
    ]
  },
  {
    _id: 5,
    room_id: 5,
    room_number: "202",
    room_type: "Double",
    floor_number: 2,
    base_price: 8000,
    descriptions: {
      en: "Twin-bed double room suited for colleagues or friends.",
      fr: "Chambre double avec lits jumeaux pour collegues ou amis."
    },
    amenities: ["wifi", "air_conditioning", "work_desk", "minibar"],
    photos: ["/media/rooms/202_main.jpg"],
    seasonal_packages: [
      { season: "winter", discount_pct: 10, min_nights: 2 }
    ]
  },
  {
    _id: 6,
    room_id: 6,
    room_number: "203",
    room_type: "Double",
    floor_number: 2,
    base_price: 8000,
    descriptions: {
      en: "Family-ready double room with optional extra crib space.",
      fr: "Chambre double familiale avec espace pour lit bebe."
    },
    amenities: ["wifi", "air_conditioning", "smart_tv", "crib_ready"],
    photos: ["/media/rooms/203_main.jpg"],
    seasonal_packages: [
      { season: "summer", discount_pct: 12, min_nights: 3 }
    ]
  },
  {
    _id: 7,
    room_id: 7,
    room_number: "301",
    room_type: "Suite",
    floor_number: 3,
    base_price: 15000,
    descriptions: {
      en: "Panoramic corner suite with private lounge and jacuzzi.",
      fr: "Suite panoramique d'angle avec salon prive et jacuzzi."
    },
    amenities: ["wifi", "air_conditioning", "minibar", "smart_tv", "espresso_bar", "robe_slippers"],
    // Polymorphic attribute: only suites carry suite_extras
    suite_extras: {
      jacuzzi: true,
      lounge_area_sqm: 42,
      panoramic_view: "Constantine Bridges"
    },
    photos: ["/media/rooms/301_lounge.jpg", "/media/rooms/301_jacuzzi.jpg"],
    seasonal_packages: [
      { season: "summer", discount_pct: 20, min_nights: 3 },
      { season: "winter", discount_pct: 10, min_nights: 2 }
    ]
  },
  {
    _id: 8,
    room_id: 8,
    room_number: "302",
    room_type: "Suite",
    floor_number: 3,
    base_price: 15000,
    descriptions: {
      en: "Executive suite with separate meeting table and kitchenette.",
      fr: "Suite executive avec table de reunion et kitchenette."
    },
    amenities: ["wifi", "air_conditioning", "minibar", "kitchenette", "meeting_table"],
    suite_extras: {
      jacuzzi: false,
      lounge_area_sqm: 38,
      panoramic_view: "City Skyline"
    },
    photos: ["/media/rooms/302_main.jpg"],
    seasonal_packages: [
      { season: "autumn", discount_pct: 15, min_nights: 3 }
    ]
  }
];

db.room_catalog.insertMany(rooms);

// 3. Guest Reviews (10,000 deterministic documents linked to PG room_id & guest_id)
const tripTypes = ["business", "family", "leisure"];
const tagPool = [
  "clean",
  "quiet",
  "fast_wifi",
  "friendly_staff",
  "great_breakfast",
  "central_location",
  "comfortable_bed",
  "room_service",
  "parking",
  "value_for_money"
];
const staffReplies = [
  "Thank you for your feedback! We look forward to welcoming you again.",
  "We appreciate your kind words and have shared them with our team.",
  "Thank you for staying with us. We noted your suggestion for improvement."
];
const comments = [
  "Very pleasant stay and smooth check-in at reception.",
  "Room was spotless and breakfast service was quick.",
  "Good location in Constantine, reliable wifi for work.",
  "Comfortable beds and helpful housekeeping staff.",
  "Enjoyed the restaurant dishes and quiet floor."
];

const TOTAL_REVIEWS = 10000;
const BATCH_SIZE = 2000;
const baseTimeMs = Date.UTC(2025, 0, 1, 10, 0, 0);

for (let start = 0; start < TOTAL_REVIEWS; start += BATCH_SIZE) {
  const batch = [];
  for (let i = start; i < start + BATCH_SIZE; i++) {
    const room = rooms[i % rooms.length];
    const guestId = (i % 5) + 1; // Matches PostgreSQL guest_id 1..5
    const tripType = tripTypes[i % tripTypes.length];

    // tripType already depends on i % 3. Ratings and trip details use slower
    // counters, otherwise every business review would get the same values.
    const j = Math.floor(i / 3);
    const k = Math.floor(i / 9);

    // Skew ratings realistically (mostly 3..5, Suites slightly higher)
    const baseScore = room.room_type === "Suite" ? 4 : 3;
    const cleanliness = Math.min(5, baseScore + (j % 3));
    const service     = Math.min(5, 3 + ((j + 1) % 3));
    const food        = Math.min(5, 2 + ((j + 2) % 4));
    const comfort     = Math.min(5, baseScore + ((j + 1) % 3));
    const overall     = Number(((cleanliness + service + food + comfort) / 4).toFixed(1));

    // Polymorphic trip_details depending on trip_type
    let tripDetails;
    if (tripType === "business") {
      tripDetails = {
        wifi_rating: 3 + (k % 3),
        workspace_ok: (i % 5) !== 0
      };
    } else if (tripType === "family") {
      tripDetails = {
        kids_friendly: (i % 4) !== 0,
        extra_bed_used: (k % 3) === 0
      };
    } else {
      tripDetails = {
        pool_used: (i % 2) === 0,
        tour_booked: (i % 4) === 0
      };
    }

    const t1 = tagPool[i % tagPool.length];
    const t2 = tagPool[(i + 3) % tagPool.length];
    const t3 = tagPool[(i + 7) % tagPool.length];
    const tags = i % 2 === 0 ? [t1, t2] : [t1, t2, t3];

    const createdAt = new Date(baseTimeMs + (i % 680) * 86400000);

    const doc = {
      _id: i + 1,
      guest_id: guestId,
      stay_id: i + 1,
      room_id: room.room_id,
      room_number: room.room_number,
      room_type: room.room_type,
      trip_type: tripType,
      overall_rating: overall,
      ratings: {
        cleanliness: cleanliness,
        service: service,
        food: food,
        comfort: comfort
      },
      trip_details: tripDetails,
      tags: tags,
      comment: comments[i % comments.length],
      created_at: createdAt
    };

    // Embed management_reply on ~44% of reviews (no separate join needed)
    if (i % 9 < 4) {
      doc.management_reply = {
        staff_name: "Meriem Rahmani",
        replied_at: new Date(createdAt.getTime() + 86400000),
        message: staffReplies[i % staffReplies.length]
      };
    }

    batch.push(doc);
  }
  db.guest_reviews.insertMany(batch, { ordered: false });
}

// 4. Supporting indexes for review queries (measured in index_study.js)
db.guest_reviews.createIndex({ trip_type: 1, created_at: -1 });
db.guest_reviews.createIndex({ tags: 1, created_at: -1 });          // multikey
db.guest_reviews.createIndex({ room_type: 1, overall_rating: -1 });

print("MongoDB seed completed successfully!");
print("room_catalog: " + db.room_catalog.countDocuments());
print("guest_reviews: " + db.guest_reviews.countDocuments());
print("Total documents: " + (db.room_catalog.countDocuments() + db.guest_reviews.countDocuments()));
