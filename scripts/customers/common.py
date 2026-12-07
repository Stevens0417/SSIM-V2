"""Hard-coded local synthetic target; no hosted credentials or arbitrary DB URLs."""
import json, os, pathlib, subprocess, urllib.request, urllib.error, uuid

ROOT = pathlib.Path(__file__).resolve().parents[2]
DB = 'ssim_customers_synthetic'
CONTAINER = 'ssim-customers-db'
REST = 'http://127.0.0.1:55533'
AUTH = 'http://127.0.0.1:55534'
ARTIFACTS = ROOT / 'artifacts/customers-account-access'

def sql(query, check=True):
    env = {k: v for k, v in os.environ.items() if k not in ('DOCKER_CONTEXT', 'DOCKER_TLS', 'DOCKER_TLS_VERIFY', 'DOCKER_CERT_PATH')}
    env['DOCKER_HOST'] = 'unix:///var/run/docker.sock'
    result = subprocess.run(['docker', 'exec', '-i', CONTAINER, 'psql', '-X', '-U', 'postgres', '-d', DB, '-v', 'ON_ERROR_STOP=1', '-Atq'], input=query, text=True, capture_output=True, env=env)
    if check and result.returncode:
        raise AssertionError(result.stderr)
    return result.stdout.strip() if check else result

def apply(path):
    path = pathlib.Path(path)
    query = path.read_text()
    if r'\ir conservation.sql' in query:
        query = query.replace(r'\ir conservation.sql', (path.parent / 'conservation.sql').read_text())
    return sql(query)

def request(path, body=None, token=None, method=None, base=REST, headers=None):
    request_headers = {'Content-Type': 'application/json', **(headers or {})}
    if token:
        request_headers['Authorization'] = 'Bearer ' + token
    req = urllib.request.Request(base + path, data=json.dumps(body).encode() if body is not None else None, headers=request_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return response.status, json.loads(response.read() or 'null')
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or 'null')

def login(account):
    body = {'email': account + '@customers.synthetic.test', 'password': 'Synthetic-only-123456!'}
    status, result = request('/token?grant_type=password', body, base=AUTH)
    if status != 200:
        status, result = request('/signup', body, base=AUTH)
    assert status == 200, 'Synthetic Auth sign-in failed (credentials/tokens omitted)'
    assert result['user']['role'] == 'authenticated'
    return result['user']['id'], result['access_token']

def lit(value):
    return "'" + str(value).replace("'", "''") + "'"

def uid(number):
    return str(uuid.UUID(int=number))

def row(name, **extra):
    return dict(customer_name=name, phone_number='555-0100', address='1 Synthetic Lane', city='Testville', province='ON', postal_code='K0A 0A0', **extra)

def persist(name, data):
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    (ARTIFACTS / name).write_text(json.dumps(data, indent=2))
