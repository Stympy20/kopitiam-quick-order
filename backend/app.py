
from flask import Flask, request, jsonify
import psycopg
from psycopg.rows import dict_row
import os
from datetime import datetime
from decimal import Decimal

app = Flask(__name__)

# Database configuration
DB_CONFIG = {
    "host": os.getenv("DB_HOST", "localhost"),
    "port": os.getenv("DB_PORT", "5432"),
    "dbname": os.getenv("DB_NAME", "kopitiam_db"),
    "user": os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD", "postgres")
}


# Database connection
def get_db_connection():
    return psycopg.connect(**DB_CONFIG, row_factory=dict_row)


# Health check endpoint
@app.route("/health", methods=["GET"])
def health():
    try:
        with get_db_connection() as conn:
            conn.execute("SELECT 1")

        return jsonify({
            "status": "healthy",
            "database": "connected"
        }), 200

    except Exception:
        return jsonify({
            "status": "unhealthy",
            "database": "disconnected"
        }), 503


# Display menu
@app.route("/menu", methods=["GET"])
def get_menu():
    try:
        with get_db_connection() as conn:
            items = conn.execute(
                "SELECT * FROM menu_items ORDER BY id"
            ).fetchall()

        for item in items:
            item["price"] = float(item["price"])

        return jsonify(items), 200

    except Exception:
        return jsonify({
            "error": "Unable to retrieve menu"
        }), 500


# Update menu availability
@app.route("/menu/<int:item_id>/availability", methods=["PATCH"])
def update_availability(item_id):
    data = request.get_json(silent=True) or {}

    if not isinstance(data.get("available"), bool):
        return jsonify({
            "error": "A boolean available value is required"
        }), 400

    try:
        with get_db_connection() as conn:
            item = conn.execute(
                """
                UPDATE menu_items
                SET available = %s
                WHERE id = %s
                RETURNING *
                """,
                (data["available"], item_id)
            ).fetchone()

        if item is None:
            return jsonify({
                "error": "Menu item not found"
            }), 404

        item["price"] = float(item["price"])

        return jsonify(item), 200

    except Exception:
        return jsonify({
            "error": "Unable to update menu availability"
        }), 500


# Create customer order
@app.route("/orders", methods=["POST"])
def create_order():
    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({
            "error": "Invalid JSON request"
        }), 400

    customer_name = data.get("customer_name")
    pickup_time = data.get("pickup_time")
    items = data.get("items")

    # Validate customer name
    if not isinstance(customer_name, str) or not customer_name.strip():
        return jsonify({
            "error": "Customer name is required"
        }), 400

    # Validate order items
    if not isinstance(items, list) or not items:
        return jsonify({
            "error": "Order items are required"
        }), 400

    # Validate pickup time
    try:
        pickup_time = datetime.fromisoformat(pickup_time)
    except (TypeError, ValueError):
        return jsonify({
            "error": "Valid ISO 8601 pickup_time is required"
        }), 400

    try:
        with get_db_connection() as conn:

            total = Decimal("0.00")
            order_items = []
            combined_items = {}

            # Combine duplicate menu items
            for item in items:

                if not isinstance(item, dict):
                    return jsonify({
                        "error": "Invalid order item"
                    }), 400

                item_id = item.get("menu_item_id")
                quantity = item.get("quantity")

                if (
                    isinstance(item_id, bool)
                    or not isinstance(item_id, int)
                    or isinstance(quantity, bool)
                    or not isinstance(quantity, int)
                    or quantity <= 0
                ):
                    return jsonify({
                        "error": "Invalid menu item ID or quantity"
                    }), 400

                combined_items[item_id] = (
                    combined_items.get(item_id, 0) + quantity
                )

            # Lock stock rows and validate combined quantities
            for item_id, quantity in sorted(combined_items.items()):

                menu_item = conn.execute(
                    """
                    SELECT * FROM menu_items
                    WHERE id = %s
                    FOR UPDATE
                    """,
                    (item_id,)
                ).fetchone()

                if menu_item is None:
                    return jsonify({
                        "error": f"Menu item {item_id} not found"
                    }), 404

                if not menu_item["available"]:
                    return jsonify({
                        "error": f"{menu_item['name']} is sold out"
                    }), 409

                if menu_item["stock_quantity"] < quantity:
                    return jsonify({
                        "error": f"Insufficient stock for {menu_item['name']}"
                    }), 409

                price = menu_item["price"]

                total += price * quantity

                order_items.append({
                    "menu_item_id": item_id,
                    "quantity": quantity,
                    "price": price
                })

            # Create order
            order = conn.execute(
                """
                INSERT INTO orders
                (customer_name, pickup_time, total_amount, status)
                VALUES (%s, %s, %s, 'Pending')
                RETURNING *
                """,
                (customer_name.strip(), pickup_time, total)
            ).fetchone()

            # Insert order items and deduct stock
            for item in order_items:

                conn.execute(
                    """
                    INSERT INTO order_items
                    (order_id, menu_item_id, quantity, unit_price)
                    VALUES (%s, %s, %s, %s)
                    """,
                    (
                        order["id"],
                        item["menu_item_id"],
                        item["quantity"],
                        item["price"]
                    )
                )

                conn.execute(
                    """
                    UPDATE menu_items
                    SET stock_quantity = stock_quantity - %s
                    WHERE id = %s
                    """,
                    (
                        item["quantity"],
                        item["menu_item_id"]
                    )
                )

        return jsonify({
            "message": "Order created successfully",
            "order_id": order["id"],
            "customer_name": order["customer_name"],
            "total_amount": float(total),
            "status": order["status"]
        }), 201

    except Exception:
        app.logger.exception("Order creation failed")

        return jsonify({
            "error": "Unable to create order"
        }), 500


# Retrieve order status
@app.route("/orders/<int:order_id>", methods=["GET"])
def get_order(order_id):
    try:
        with get_db_connection() as conn:

            order = conn.execute(
                """
                SELECT *
                FROM orders
                WHERE id = %s
                """,
                (order_id,)
            ).fetchone()

            if order is None:
                return jsonify({
                    "error": "Order not found"
                }), 404

            items = conn.execute(
                """
                SELECT
                    oi.menu_item_id,
                    mi.name,
                    oi.quantity,
                    oi.unit_price
                FROM order_items oi
                JOIN menu_items mi
                    ON oi.menu_item_id = mi.id
                WHERE oi.order_id = %s
                ORDER BY oi.id
                """,
                (order_id,)
            ).fetchall()

        order["total_amount"] = float(order["total_amount"])

        for item in items:
            item["unit_price"] = float(item["unit_price"])

        return jsonify({
            "order_id": order["id"],
            "customer_name": order["customer_name"],
            "pickup_time": order["pickup_time"].isoformat(),
            "total_amount": order["total_amount"],
            "status": order["status"],
            "items": items
        }), 200

    except Exception:
        app.logger.exception("Order retrieval failed")

        return jsonify({
            "error": "Unable to retrieve order"
        }), 500


# Run Flask application
if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
