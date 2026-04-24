from ..auth.middleware import validate_token
def handle(req):
    return validate_token(req.token)
