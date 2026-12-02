// =====================================================
// Hotel Management System — MongoDB Meaningful Queries
// Database: hotel_management_nosql
// Collections: room_catalog (8 docs), guest_reviews (10,000 docs)
// =====================================================

db = db.getSiblingDB("hotel_management_nosql");

// Query 1: Nested Document Query (Dot Notation)
// Find recent business reviews with high cleanliness and strong Wi-Fi.
print("\n===== Query 1: Top 5 Business Reviews (Cleanliness >= 4 & Wi-Fi >= 4) =====");
db.guest_reviews.find(
  {
    trip_type: "business",
    "ratings.cleanliness": { $gte: 4 },
    "trip_details.wifi_rating": { $gte: 4 }
  },
  {
    _id: 1,
    room_number: 1,
    room_type: 1,
    overall_rating: 1,
    "ratings.cleanliness": 1,
    "trip_details.wifi_rating": 1,
    created_at: 1
  }
)
  .sort({ created_at: -1 })
  .limit(5)
  .forEach(printjson);

// Query 2: Embedded Array Query ($elemMatch)
// Find rooms in room_catalog offering a summer package with >= 10% discount.
print("\n===== Query 2: Rooms with Summer Seasonal Discount >= 10% ($elemMatch) =====");
db.room_catalog.find(
  {
    seasonal_packages: {
      $elemMatch: {
        season: "summer",
        discount_pct: { $gte: 10 }
      }
    }
  },
  {
    _id: 0,
    room_number: 1,
    room_type: 1,
    base_price: 1,
    seasonal_packages: 1,
    suite_extras: 1
  }
)
  .sort({ room_number: 1 })
  .forEach(printjson);

// Query 3: Aggregation Pipeline ($group + $avg + $sort)
// Compute review volume and average sub-ratings by room type.
print("\n===== Query 3: Average Ratings per Room Type =====");
db.guest_reviews.aggregate([
  {
    $group: {
      _id: "$room_type",
      review_count: { $sum: 1 },
      avg_overall:     { $avg: "$overall_rating" },
      avg_cleanliness: { $avg: "$ratings.cleanliness" },
      avg_service:     { $avg: "$ratings.service" },
      avg_food:        { $avg: "$ratings.food" }
    }
  },
  {
    $project: {
      _id: 1,
      review_count: 1,
      avg_overall:     { $round: ["$avg_overall", 2] },
      avg_cleanliness: { $round: ["$avg_cleanliness", 2] },
      avg_service:     { $round: ["$avg_service", 2] },
      avg_food:        { $round: ["$avg_food", 2] }
    }
  },
  { $sort: { avg_overall: -1 } }
]).forEach(printjson);

// Query 4: Aggregation Pipeline ($unwind + $group + $sort + $limit)
// Rank the top 5 most mentioned review tags and their average overall rating.
print("\n===== Query 4: Top 5 Most Frequent Review Tags =====");
db.guest_reviews.aggregate([
  { $unwind: "$tags" },
  {
    $group: {
      _id: "$tags",
      mentions: { $sum: 1 },
      avg_rating: { $avg: "$overall_rating" }
    }
  },
  {
    $project: {
      _id: 1,
      mentions: 1,
      avg_rating: { $round: ["$avg_rating", 2] }
    }
  },
  { $sort: { mentions: -1 } },
  { $limit: 5 }
]).forEach(printjson);

// Query 5: Aggregation Pipeline ($group + $cond)
// Compare review counts, average rating, and embedded management reply rate by trip type.
print("\n===== Query 5: Review Volume & Management Reply Rate by Trip Type =====");
db.guest_reviews.aggregate([
  {
    $group: {
      _id: "$trip_type",
      total_reviews: { $sum: 1 },
      avg_overall: { $avg: "$overall_rating" },
      replied_count: {
        $sum: {
          $cond: [{ $ifNull: ["$management_reply", false] }, 1, 0]
        }
      }
    }
  },
  {
    $project: {
      _id: 1,
      total_reviews: 1,
      avg_overall: { $round: ["$avg_overall", 2] },
      replied_count: 1,
      reply_rate_pct: {
        $round: [
          { $multiply: [{ $divide: ["$replied_count", "$total_reviews"] }, 100] },
          1
        ]
      }
    }
  },
  { $sort: { total_reviews: -1 } }
]).forEach(printjson);
