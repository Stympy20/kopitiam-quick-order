
import json
import urllib.request
import urllib.error
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from datetime import datetime, timedelta

URL = "http://localhost:5000/orders"

barrier = Barrier(2)

pickup_time = (
    datetime.now() + timedelta(hours=1)
).isoformat()


def place_order(customer):
    data = {
        "customer_name": customer,
        "pickup_time": pickup_time,
        "items": [
            {
                "menu_item_id": 1,
                "quantity": 1
            }
        ]
    }

    barrier.wait()

    request = urllib.request.Request(
        URL,
        data=json.dumps(data).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST"
    )

    try:
        with urllib.request.urlopen(request) as response:
            return customer, response.status, response.read().decode()

    except urllib.error.HTTPError as error:
        return customer, error.code, error.read().decode()


with ThreadPoolExecutor(max_workers=2) as executor:

    futures = [
        executor.submit(place_order, "Customer A"),
        executor.submit(place_order, "Customer B")
    ]

    for future in futures:
        customer, status, result = future.result()

        print(f"\n{customer}")
        print(f"HTTP Status: {status}")
        print(f"Response: {result}")
