// =====================================================
// Hotel Management System - MongoDB index study
// Measures three review queries without and with indexes,
// using explain("executionStats"), then the cost of the indexes.
// The indexes of seed.js are dropped, then created again.
// =====================================================

db = db.getSiblingDB("hotel_management_nosql");
const reviews = db.guest_reviews;

const indexes = [
  { trip_type: 1, created_at: -1 },
  { tags: 1, created_at: -1 },        // multikey: one entry per tag
  { room_type: 1, overall_rating: -1 }
];

const queries = [
  {
    name: "A. Latest 5 good business reviews (query 1)",
    filter: {
      trip_type: "business",
      "ratings.cleanliness": { $gte: 4 },
      "trip_details.wifi_rating": { $gte: 4 }
    },
    sort: { created_at: -1 },
    limit: 5
  },
  {
    name: "B. Latest 10 reviews with the tag parking",
    filter: { tags: "parking" },
    sort: { created_at: -1 },
    limit: 10
  },
  {
    name: "C. Best 10 reviews of the suites",
    filter: { room_type: "Suite" },
    sort: { overall_rating: -1 },
    limit: 10
  },
  {
    name: "D. Counter-example: average rating per tag (query 4)",
    pipeline: [
      { $unwind: "$tags" },
      { $group: { _id: "$tags", avg_rating: { $avg: "$overall_rating" } } }
    ]
  }
];

// Example: { stage: "SORT", inputStage: { stage: "COLLSCAN" } } -> "SORT < COLLSCAN"
function stages(plan) {
  return plan.inputStage ? plan.stage + " < " + stages(plan.inputStage) : plan.stage;
}

function run(q) {
  return q.pipeline
    ? reviews.aggregate(q.pipeline).toArray()
    : reviews.find(q.filter).sort(q.sort).limit(q.limit).toArray();
}

// Median time of 200 real executions, in milliseconds.
function medianTime(q) {
  const times = [];
  for (let n = 0; n < 200; n++) {
    const start = process.hrtime.bigint();
    run(q);
    times.push(Number(process.hrtime.bigint() - start) / 1e6);
  }
  times.sort((a, b) => a - b);
  return Number(times[100].toFixed(2));
}

function measure(title) {
  print("\n===== " + title + " =====");
  queries.forEach(function (q) {
    const explained = q.pipeline
      ? reviews.explain("executionStats").aggregate(q.pipeline).stages[0].$cursor
      : reviews.find(q.filter).sort(q.sort).limit(q.limit).explain("executionStats");
    const plan = explained.queryPlanner.winningPlan;
    const stats = explained.executionStats;
    print(q.name);
    print("   plan: " + stages(plan.queryPlan || plan));
    print("   documents read: " + stats.totalDocsExamined +
          " | index keys read: " + stats.totalKeysExamined +
          " | results: " + run(q).length +
          " | median time: " + medianTime(q) + " ms");
  });
}

// Median time to insert all the reviews into a temporary collection.
function insertTime(withIndexes) {
  const docs = reviews.find().toArray();
  const times = [];
  for (let n = 0; n < 7; n++) {
    db.index_study_tmp.drop();
    db.createCollection("index_study_tmp");
    if (withIndexes) indexes.forEach((key) => db.index_study_tmp.createIndex(key));
    const start = process.hrtime.bigint();
    db.index_study_tmp.insertMany(docs);
    times.push(Number(process.hrtime.bigint() - start) / 1e6);
  }
  db.index_study_tmp.drop();
  times.sort((a, b) => a - b);
  return Math.round(times[3]);
}

reviews.dropIndexes();               // keeps only the _id index
measure("WITHOUT INDEXES");

indexes.forEach((key) => reviews.createIndex(key));
measure("WITH INDEXES");

print("\n===== COST OF THE INDEXES =====");
print("insert 10,000 reviews without indexes: " + insertTime(false) + " ms");
print("insert 10,000 reviews with indexes:    " + insertTime(true) + " ms");
const sizes = reviews.stats().indexSizes;
Object.keys(sizes).forEach((name) => print(name + ": " + Math.round(sizes[name] / 1024) + " KB"));
print("data size: " + Math.round(reviews.stats().size / 1024) + " KB");
