
from flask import Flask, request, jsonify
import psycopg
from psycopg.rows import dict_row
import os
import logging
from datetime import datetime
from decimal import Decimal

app = Flask(__name__)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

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
    return psycopg.connect(
        **DB_CONFIG,
        row_factory=dict_row
    )


# Convert database values into JSON-friendly values
def serialize_value(value):
    if isinstance(value, Decimal):
        return float(value)

    if isinstance(value, datetime):
        return value.isoformat()

    return value


def serialize_row(row):
    if row is None:
        return None

    return {
        key: serialize_value(value)
        for key, value in row.items()
    }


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
        logger.exception("Health check failed")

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
                """
                SELECT
                    id,
                    name,
                    description,
                    price,
                    available,
                    stock_quantity
                FROM menu_items
                ORDER BY id
                """
            ).fetchall()

        result = []

        for item in items:
            item["available"] = (
                item["available"]
                and item["stock_quantity"] > 0
            )

            result.append(serialize_row(item))

        return jsonify(result), 200

    except Exception:
        logger.exception("Unable to retrieve menu")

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
                SET available = (
                    %s AND stock_quantity > 0
                )
                WHERE id = %s
                RETURNING *
                """,
                (data["available"], item_id)
            ).fetchone()

        if item is None:
            return jsonify({
                "error": "Menu item not found"
            }), 404

        return jsonify(serialize_row(item)), 200

    except Exception:
        logger.exception("Unable to update availability")

        return jsonify({
            "error": "Unable to update availability"
        }), 500


# Create customer order
@app.route("/orders", methods=["POST"])
def create_order():
    data = request.get_json(silent=True) or {}

    customer_name = data.get("customer_name")
    pickup_time = data.get("pickup_time")
    items = data.get("items")

    # Validate customer name
    if (
        not isinstance(customer_name, str)
        or not customer_name.strip()
    ):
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

    # Validate and combine duplicate menu items
    quantities = {}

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
            or item_id <= 0
            or quantity <= 0
        ):
            return jsonify({
                "error": "Invalid menu item ID or quantity"
            }), 400

        quantities[item_id] = (
            quantities.get(item_id, 0) + quantity
        )

    try:
        with get_db_connection() as conn:

            total = Decimal("0.00")
            order_items = []

            # Lock menu rows in consistent order
            # to prevent overselling and reduce deadlocks
            for item_id in sorted(quantities.keys()):

                quantity = quantities[item_id]

                menu_item = conn.execute(
                    """
                    SELECT *
                    FROM menu_items
                    WHERE id = %s
                    FOR UPDATE
                    """,
                    (item_id,)
                ).fetchone()

                if menu_item is None:
                    return jsonify({
                        "error": f"Menu item {item_id} not found"
                    }), 404

                if (
                    not menu_item["available"]
                    or menu_item["stock_quantity"] <= 0
                ):
                    return jsonify({
                        "error": f"{menu_item['name']} is sold out"
                    }), 409

                if menu_item["stock_quantity"] < quantity:
                    return jsonify({
                        "error": (
                            f"Insufficient stock for "
                            f"{menu_item['name']}"
                        )
                    }), 409

                price = menu_item["price"]

                total += price * quantity

                order_items.append({
                    "menu_item_id": item_id,
                    "name": menu_item["name"],
                    "quantity": quantity,
                    "price": price
                })

            # Create order
            order = conn.execute(
                """
                INSERT INTO orders
                (
                    customer_name,
                    pickup_time,
                    total_amount,
                    status
                )
                VALUES (%s, %s, %s, 'Pending')
                RETURNING *
                """,
                (
                    customer_name.strip(),
                    pickup_time,
                    total
                )
            ).fetchone()

            # Save order items and deduct stock
            for item in order_items:

                conn.execute(
                    """
                    INSERT INTO order_items
                    (
                        order_id,
                        menu_item_id,
                        quantity,
                        unit_price
                    )
                    VALUES (%s, %s, %s, %s)
                    """,
                    (
                        order["id"],
                        item["menu_item_id"],
                        item["quantity"],
                        item["price"]
                    )
                )

                # Update stock and availability together
                conn.execute(
                    """
                    UPDATE menu_items
                    SET
                        stock_quantity = stock_quantity - %s,
                        available = (
                            stock_quantity - %s
                        ) > 0
                    WHERE id = %s
                    """,
                    (
                        item["quantity"],
                        item["quantity"],
                        item["menu_item_id"]
                    )
                )

        # Transaction commits successfully here
        return jsonify({
            "message": "Order created successfully",
            "order_id": order["id"],
            "customer_name": order["customer_name"],
            "pickup_time": pickup_time.isoformat(),
            "total_amount": float(total),
            "status": order["status"],
            "items": [
                {
                    "menu_item_id": item["menu_item_id"],
                    "name": item["name"],
                    "quantity": item["quantity"],
                    "unit_price": float(item["price"])
                }
                for item in order_items
            ]
        }), 201

    except Exception:
        logger.exception("Unable to create order")

        return jsonify({
            "error": "Unable to create order"
        }), 500


# Retrieve all orders
@app.route("/orders", methods=["GET"])
def get_orders():
    try:
        with get_db_connection() as conn:

            orders = conn.execute(
                """
                SELECT
                    id,
                    customer_name,
                    pickup_time,
                    total_amount,
                    status,
                    created_at
                FROM orders
                ORDER BY created_at DESC
                """
            ).fetchall()

            result = []

            for order in orders:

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
                    (order["id"],)
                ).fetchall()

                result.append({
                    "order_id": order["id"],
                    "customer_name": order["customer_name"],
                    "pickup_time": serialize_value(
                        order["pickup_time"]
                    ),
                    "total_amount": float(order["total_amount"]),
                    "status": order["status"],
                    "created_at": serialize_value(
                        order["created_at"]
                    ),
                    "items": [
                        serialize_row(item)
                        for item in items
                    ]
                })

        return jsonify(result), 200

    except Exception:
        logger.exception("Unable to retrieve order history")

        return jsonify({
            "error": "Unable to retrieve order history"
        }), 500


# Update order status
@app.route("/orders/<int:order_id>/status", methods=["PATCH"])
def update_order_status(order_id):
    data = request.get_json(silent=True) or {}

    status = data.get("status")

    # Validate order status
    allowed_statuses = [
        "Pending",
        "Preparing",
        "Ready",
        "Completed",
        "Cancelled"
    ]

    if not isinstance(status, str) or status not in allowed_statuses:
        return jsonify({
            "error": "Invalid order status"
        }), 400

    # Define allowed status transitions
    allowed_transitions = {
        "Pending": ["Preparing", "Cancelled"],
        "Preparing": ["Ready", "Cancelled"],
        "Ready": ["Completed"],
        "Completed": [],
        "Cancelled": []
    }

    try:
        with get_db_connection() as conn:

            # Retrieve and lock the order
            order = conn.execute(
                """
                SELECT id, status
                FROM orders
                WHERE id = %s
                FOR UPDATE
                """,
                (order_id,)
            ).fetchone()

            if order is None:
                return jsonify({
                    "error": "Order not found"
                }), 404

            current_status = order["status"]

            # Check whether the transition is allowed
            if status not in allowed_transitions.get(current_status, []):
                return jsonify({
                    "error": (
                        f"Cannot change order status from "
                        f"{current_status} to {status}"
                    )
                }), 400

            # Update order status
            updated_order = conn.execute(
                """
                UPDATE orders
                SET status = %s
                WHERE id = %s
                RETURNING id, status
                """,
                (status, order_id)
            ).fetchone()

        return jsonify({
            "message": "Order status updated successfully",
            "order_id": updated_order["id"],
            "previous_status": current_status,
            "status": updated_order["status"]
        }), 200

    except Exception:
        logger.exception("Unable to update order status")

        return jsonify({
            "error": "Unable to update order status"
        }), 500


# Retrieve a specific order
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

        return jsonify({
            "order_id": order["id"],
            "customer_name": order["customer_name"],
            "pickup_time": serialize_value(
                order["pickup_time"]
            ),
            "total_amount": float(order["total_amount"]),
            "status": order["status"],
            "items": [
                serialize_row(item)
                for item in items
            ]
        }), 200

    except Exception:
        logger.exception("Unable to retrieve order")

        return jsonify({
            "error": "Unable to retrieve order"
        }), 500


# Run Flask application
if __name__ == "__main__":
    app.run(
        host="0.0.0.0",
        port=5000,
        debug=False
    )
