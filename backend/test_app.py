
import unittest
from unittest.mock import MagicMock, patch

import app


class KopitiamAPITest(unittest.TestCase):

    def setUp(self):
        self.client = app.app.test_client()

    @patch("app.get_db_connection")
    def test_health_check_success(self, mock_db):
        connection = MagicMock()
        connection.__enter__.return_value = connection
        mock_db.return_value = connection

        response = self.client.get("/health")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_json()["status"], "healthy")
        self.assertEqual(response.get_json()["database"], "connected")

    def test_create_order_missing_customer_name(self):
        response = self.client.post(
            "/orders",
            json={
                "pickup_time": "2026-12-11T12:00:00",
                "items": [{"menu_item_id": 1, "quantity": 1}]
            }
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn("Customer name is required", response.get_json()["error"])

    def test_create_order_missing_items(self):
        response = self.client.post(
            "/orders",
            json={
                "customer_name": "Test Customer",
                "pickup_time": "2026-12-11T12:00:00",
                "items": []
            }
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn("Order items are required", response.get_json()["error"])

    def test_create_order_invalid_pickup_time(self):
        response = self.client.post(
            "/orders",
            json={
                "customer_name": "Test Customer",
                "pickup_time": "invalid-date",
                "items": [{"menu_item_id": 1, "quantity": 1}]
            }
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn("Valid ISO 8601 pickup_time", response.get_json()["error"])

    def test_create_order_invalid_quantity(self):
        response = self.client.post(
            "/orders",
            json={
                "customer_name": "Test Customer",
                "pickup_time": "2026-12-11T12:00:00",
                "items": [{"menu_item_id": 1, "quantity": 0}]
            }
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn("Invalid menu item ID or quantity", response.get_json()["error"])

    def test_update_order_invalid_status(self):
        response = self.client.patch(
            "/orders/1/status",
            json={"status": "Cooking"}
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn("Invalid order status", response.get_json()["error"])


if __name__ == "__main__":
    unittest.main()
