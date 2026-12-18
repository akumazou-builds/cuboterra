extends RefCounted
## Convite recebido por um canal de confiança. A chave privada TLS nunca sai
## do anfitrião nem toca o disco. O segredo limita a entrada a quem tem convite.

const SERVER_NAME := "cuboterra-lan.invalid"
const PREFIX := "CUB6"
const MAX_INVITE_LENGTH := 4096
const SECRET_BYTES := 32


static func issue() -> Dictionary:
    var crypto := Crypto.new()
    var key := crypto.generate_rsa(2048)
    if key == null:
        return {}
    var certificate := crypto.generate_self_signed_certificate(key, "CN=" + SERVER_NAME + ",O=Cuboterra,C=BR")
    if certificate == null:
        return {}
    # Na Godot 4.7.2 save_to_string lê o terminador NUL do PEM como
    # Unicode. A escrita PEM nativa preserva os bytes sem esse terminador.
    # Só o certificado público usa este arquivo temporário; nunca a chave.
    var nonce := crypto.generate_random_bytes(16)
    if nonce.size() != 16:
        return {}
    var temp := "user://.lan-public-%s.pem" % nonce.hex_encode()
    if certificate.save(temp) != OK:
        DirAccess.remove_absolute(temp)
        return {}
    var public_pem := FileAccess.get_file_as_string(temp)
    DirAccess.remove_absolute(temp)
    if public_pem.is_empty():
        return {}
    return {
        "tls": TLSOptions.server(key, certificate),
        "public_pem": public_pem,
    }


static func mint_invite(public_pem: String) -> Dictionary:
    if public_pem.is_empty():
        return {}
    var token := Crypto.new().generate_random_bytes(SECRET_BYTES)
    if token.size() != SECRET_BYTES:
        return {}
    var secret := token.hex_encode()
    return {
        "invite": "%s.%s.%s" % [PREFIX, Marshalls.raw_to_base64(public_pem.to_utf8_buffer()), secret],
        "secret": secret,
    }


static func open_invite(code: String) -> Dictionary:
    var trimmed := code.strip_edges()
    if trimmed.length() > MAX_INVITE_LENGTH:
        return {}
    var parts := trimmed.split(".")
    if parts.size() != 3 or parts[0] != PREFIX or not is_secret(parts[2]):
        return {}
    var pem_bytes := Marshalls.base64_to_raw(parts[1])
    if pem_bytes.has(0) or Marshalls.raw_to_base64(pem_bytes) != parts[1]:
        return {}
    var public_pem := pem_bytes.get_string_from_utf8()
    if not public_pem.begins_with("-----BEGIN CERTIFICATE-----") \
            or public_pem.count("-----BEGIN CERTIFICATE-----") != 1 \
            or not public_pem.strip_edges().ends_with("-----END CERTIFICATE-----"):
        return {}
    var certificate := X509Certificate.new()
    if certificate.load_from_string(public_pem) != OK:
        return {}
    return {"tls": TLSOptions.client(certificate, SERVER_NAME), "secret": parts[2]}


static func is_secret(value: String) -> bool:
    if value.length() != SECRET_BYTES * 2:
        return false
    for c in value:
        if not c in "0123456789abcdef":
            return false
    return true
