# Library for Tiltfile and apps/*/app.star: lib = load_dynamic('.../lib/lib.star')['globals'].
# Convention: every library file exports its public names as struct `globals` at the end.

# generic Tilt/Helm helpers: lib.helm(), lib.flatten(), lib.to_struct(), lib.merge()
misc = load_dynamic('./misc.star')['globals']
# the local domain *.localhost.direct: lib.hostname(), lib.url(), lib.certificate()
domain = load_dynamic('./domain.star')['globals']

globals = misc + domain
