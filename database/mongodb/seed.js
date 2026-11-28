
// ============================================
// Hotel Management System - MongoDB Seed Data
// Database: hotel_management_nosql
// Collections: 5
// Total documents: 12
// ============================================

db = db.getSiblingDB("hotel_management_nosql");

// 1. Clear existing collections
db.guests.deleteMany({});
db.reservations.deleteMany({});
db.restaurant_orders.deleteMany({});
db.menu_items.deleteMany({});
db.service_requests.deleteMany({});

// 2. Guests
db.guests.insertMany([
  {
    _id: 20,
    first_name: "Ahmed",
    last_name: "Benali",
    email: "ahmed@example.com",
    phone: "0550000001",
    address: {
      street: "Rue Didouche Mourad",
      city: "Constantine",
      postal_code: "25000",
      country: "Algeria"
    }
  },
  {
    _id: 21,
    first_name: "Sara",
    last_name: "Mansouri",
    email: "sara@example.com",
    phone: "0550000002",
    address: {
      street: "Rue des Freres",
      city: "Constantine",
      postal_code: "25000",
      country: "Algeria"
    }
  }
]);

// 3. Reservations
db.reservations.insertMany([
  {
    _id: 1,
    guest_id: 20,
    booking_date: ISODate("2026-11-20"),
    status: "confirmed",
    rooms: [
      {
        room_number: "101",
        check_in_date: ISODate("2026-11-28"),
        check_out_date: ISODate("2026-12-02"),
        nightly_price: 5000
      }
    ]
  },
  {
    _id: 2,
    guest_id: 21,
    booking_date: ISODate("2026-11-21"),
    status: "confirmed",
    rooms: [
      {
        room_number: "102",
        check_in_date: ISODate("2026-11-28"),
        check_out_date: ISODate("2026-11-30"),
        nightly_price: 4000
      }
    ]
  }
]);

// 4. Menu Items
db.menu_items.insertMany([
  {
    _id: 1,
    name: "Chicken Burger",
    category: "Main Course",
    price: 1200,
    available: true
  },
  {
    _id: 2,
    name: "Caesar Salad",
    category: "Salads",
    price: 800,
    available: true
  },
  {
    _id: 3,
    name: "Orange Juice",
    category: "Drinks",
    price: 400,
    available: true
  },
  {
    _id: 4,
    name: "Chocolate Cake",
    category: "Desserts",
    price: 600,
    available: true
  }
]);

// 5. Restaurant Orders
db.restaurant_orders.insertMany([
  {
    _id: 1,
    order_type: "guest",
    guest_id: 20,
    order_date: ISODate("2026-11-28T12:00:00Z"),
    status: "served",
    items: [
      {
        menu_item_id: 1,
        name: "Chicken Burger",
        quantity: 2,
        unit_price: 1200
      },
      {
        menu_item_id: 3,
        name: "Orange Juice",
        quantity: 2,
        unit_price: 400
      }
    ],
    total_amount: 3200
  },
  {
    _id: 2,
    order_type: "external",
    external_customer: {
      name: "Karim Mansouri",
      phone: "0550000003"
    },
    order_date: ISODate("2026-11-28T13:00:00Z"),
    status: "served",
    items: [
      {
        menu_item_id: 2,
        name: "Caesar Salad",
        quantity: 2,
        unit_price: 800
      },
      {
        menu_item_id: 4,
        name: "Chocolate Cake",
        quantity: 1,
        unit_price: 600
      }
    ],
    total_amount: 2200
  }
]);

// 6. Service Requests
db.service_requests.insertMany([
  {
    _id: 1,
    guest_id: 20,
    room_number: "101",
    service_name: "Room Cleaning",
    quantity: 1,
    unit_price: 500,
    request_date: ISODate("2026-11-28T09:00:00Z"),
    status: "completed"
  },
  {
    _id: 2,
    guest_id: 21,
    room_number: "102",
    service_name: "Laundry Service",
    quantity: 2,
    unit_price: 300,
    request_date: ISODate("2026-11-28T10:00:00Z"),
    status: "pending"
  }
]);

// 7. Display insertion summary
print("MongoDB seed completed successfully!");

print("Guests: " + db.guests.countDocuments());
print("Reservations: " + db.reservations.countDocuments());
print("Menu Items: " + db.menu_items.countDocuments());
print("Restaurant Orders: " + db.restaurant_orders.countDocuments());
print("Service Requests: " + db.service_requests.countDocuments());

print("Total Documents: " +
  (
    db.guests.countDocuments() +
    db.reservations.countDocuments() +
    db.menu_items.countDocuments() +
    db.restaurant_orders.countDocuments() +
    db.service_requests.countDocuments()
  )
);
