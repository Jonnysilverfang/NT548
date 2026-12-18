import json
import logging
import os
import time
import urllib.error
import urllib.request

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

codedeploy = boto3.client("codedeploy")
secretsmanager = boto3.client("secretsmanager")

TEST_BASE_URL = os.environ["TEST_BASE_URL"].rstrip("/")
APP_SECRET_ARN = os.environ["APP_SECRET_ARN"]
ADMIN_EMAIL = os.environ.get("ADMIN_EMAIL", "admin@nt548.local")


def _http_request(method: str, url: str, body: dict | None = None, headers: dict | None = None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req_headers = {"Accept": "application/json"}
    if body is not None:
        req_headers["Content-Type"] = "application/json"
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=data, headers=req_headers, method=method)
    with urllib.request.urlopen(req, timeout=10) as resp:
        raw = resp.read().decode("utf-8", errors="replace")
        return resp.status, raw


def _get_admin_password() -> str:
    resp = secretsmanager.get_secret_value(SecretId=APP_SECRET_ARN)
    secret = json.loads(resp["SecretString"])
    return secret["ADMIN_PASSWORD"]


def _detect_service(deployment_id: str) -> str:
    dep = codedeploy.get_deployment(deploymentId=deployment_id)["deploymentInfo"]
    dg_name = dep.get("deploymentGroupName", "")
    for svc in ("frontend", "user", "product", "order"):
        if f"-{svc}-" in dg_name or dg_name.endswith(f"-{svc}"):
            return svc
    raise RuntimeError(f"Cannot infer service from deploymentGroupName={dg_name!r}")


def _login_and_get_token() -> str:
    password = _get_admin_password()
    status, raw = _http_request(
        "POST",
        f"{TEST_BASE_URL}/api/users/login",
        body={"email": ADMIN_EMAIL, "password": password},
    )
    if status != 200:
        raise RuntimeError(f"Login failed with HTTP {status}: {raw}")
    token = json.loads(raw).get("access_token", "")
    if not token:
        raise RuntimeError(f"Missing access_token in login response: {raw}")
    return token


def _validate_service(service: str) -> None:
    if service == "frontend":
        status, raw = _http_request("GET", f"{TEST_BASE_URL}/health")
        if status != 200:
            raise RuntimeError(f"Frontend /health returned HTTP {status}: {raw}")
        root_status, _ = _http_request("GET", f"{TEST_BASE_URL}/")
        if root_status != 200:
            raise RuntimeError(f"Frontend / returned HTTP {root_status}")
        logger.info("Frontend /health and / OK (HTTP 200)")
        return

    token = _login_and_get_token()
    if service == "user":
        logger.info("User login validation OK (JWT issued)")
        return

    endpoint = "/api/products" if service == "product" else "/api/orders"
    status, raw = _http_request(
        "GET",
        f"{TEST_BASE_URL}{endpoint}",
        headers={"Authorization": f"Bearer {token}"},
    )
    if status != 200:
        raise RuntimeError(f"{service} {endpoint} returned HTTP {status}: {raw}")
    logger.info("%s %s OK (HTTP 200)", service, endpoint)


def lambda_handler(event, context):
    """CodeDeploy AfterAllowTestTraffic lifecycle hook validating Green tasks on :8080."""
    logger.info("Received CodeDeploy hook event: %s", json.dumps(event))
    deployment_id = event["DeploymentId"]
    hook_exec_id = event["LifecycleEventHookExecutionId"]
    status = "Failed"

    try:
        service = _detect_service(deployment_id)
        logger.info(
            "Waiting 8s for ALB :8080 test listener propagation before validating service=%s on %s",
            service,
            TEST_BASE_URL,
        )
        time.sleep(8)
        last_err = None
        consecutive_ok = 0
        for attempt in range(1, 7):
            try:
                _validate_service(service)
                consecutive_ok += 1
                logger.info("Validation pass %d/2 on attempt %d/6 for %s", consecutive_ok, attempt, service)
                if consecutive_ok >= 2:
                    status = "Succeeded"
                    break
                time.sleep(3)
            except (urllib.error.URLError, urllib.error.HTTPError, RuntimeError, ValueError) as exc:
                consecutive_ok = 0
                last_err = exc
                logger.warning("Attempt %d/6 failed for %s: %s", attempt, service, exc)
                if attempt < 6:
                    time.sleep(5)
        if status != "Succeeded":
            logger.error("Validation failed after retries: %s", last_err)
    except Exception as exc:
        logger.exception("Unhandled error in CodeDeploy validation hook: %s", exc)
        status = "Failed"

    codedeploy.put_lifecycle_event_hook_execution_status(
        deploymentId=deployment_id,
        lifecycleEventHookExecutionId=hook_exec_id,
        status=status,
    )
    logger.info("Reported hook status=%s for deployment=%s", status, deployment_id)
    return {"status": status, "deploymentId": deployment_id}
