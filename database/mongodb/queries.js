
// ============================================
// Hotel Management System - MongoDB Queries
// Database: hotel_management_nosql
// MongoDB Version: 8.0
// Total Queries: 5
// ============================================

// Select the project database
db = db.getSiblingDB("hotel_management_nosql");

// ============================================
// Query 1: Find Guests by Nested Field
// Feature: Nested Documents / Dot Notation
// Objective: Find guests living in Constantine
// ============================================

print("\n===== Query 1: Guests in Constantine =====");

db.guests.find(
  { "address.city": "Constantine" },
  {
    _id: 1,
    first_name: 1,
    last_name: 1,
    "address.city": 1
  }
).forEach(printjson);

// ============================================
// Query 2: Find Reservations Using $elemMatch
// Feature: Array Queries
// Objective: Find reservations containing a room
// with a nightly price greater than or equal to 4500
// ============================================

print("\n===== Query 2: Reservations Using $elemMatch =====");

db.reservations.find({
  rooms: {
    $elemMatch: {
      nightly_price: { $gte: 4500 }
    }
  }
}).forEach(printjson);

// ============================================
// Query 3: Calculate Restaurant Order Totals
// Feature: Aggregation Pipeline
// Operators: $unwind, $group, $first, $sum, $multiply
// Objective: Calculate each order total from its items
// ============================================

print("\n===== Query 3: Calculate Restaurant Order Totals =====");

db.restaurant_orders.aggregate([
  {
    $unwind: "$items"
  },
  {
    $group: {
      _id: "$_id",
      order_type: { $first: "$order_type" },
      calculated_total: {
        $sum: {
          $multiply: ["$items.quantity", "$items.unit_price"]
        }
      }
    }
  },
  {
    $sort: { _id: 1 }
  }
]).forEach(printjson);


// ============================================
// Query 4: Join Reservations with Guests
// Feature: $lookup
// Objective: Display each reservation with its guest name
// ============================================

print("\n===== Query 4: Join Reservations with Guests =====");

db.reservations.aggregate([
  {
    $lookup: {
      from: "guests",
      localField: "guest_id",
      foreignField: "_id",
      as: "guest_info"
    }
  },
  {
    $unwind: "$guest_info"
  },
  {
    $project: {
      _id: 1,
      status: 1,
      guest_name: {
        $concat: [
          "$guest_info.first_name",
          " ",
          "$guest_info.last_name"
        ]
      }
    }
  }
]).forEach(printjson);




// ============================================
// Query 5: Group Service Requests by Status
// Feature: Aggregation Pipeline
// Operators: $group, $sum, $multiply
// Objective: Calculate request count and total cost
// for each service request status
// ============================================

print("\n===== Query 5: Group Service Requests by Status =====");

db.service_requests.aggregate([
  {
    $group: {
      _id: "$status",
      total_requests: { $sum: 1 },
      total_cost: {
        $sum: {
          $multiply: ["$quantity", "$unit_price"]
        }
      }
    }
  },
  {
    $sort: { _id: 1 }
  }
]).forEach(printjson);