#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Read build settings as data. Shell consumers never evaluate the output."""
import argparse
import configparser
import os
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
KEYS = {'build': {'region', 'jobs', 'cross_compile'}, 'rootfs': {'suite', 'image_size'},
        'linux': {'repository'}}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def settings(args):
    cfg = configparser.ConfigParser(interpolation=None, delimiters=('=',))
    for name in ('build.conf', 'sources.conf', 'local.conf'):
        path = ROOT / name
        if name == 'local.conf' and not os.path.lexists(path):
            continue
        with path.open(encoding='utf-8') as f:
            cfg.read_file(f)
    require(not cfg.defaults(), 'DEFAULT is not supported')
    for section in cfg.sections():
        keys = KEYS.get(section)
        if re.fullmatch(r'debian\.[A-Za-z0-9_-]+', section):
            keys = {'mirror', 'security_mirror'}
        require(keys is not None, f'Unknown section: {section}')
        for k, v in cfg[section].items():
            require(k in keys and v and v.isprintable(), f'Invalid setting: {section}.{k}')

    def get(section, key, env, option=None):
        value = option if option is not None else os.getenv(env, cfg.get(section, key, fallback=''))
        require(value and value.isprintable(), f'Missing or invalid {section}.{key}')
        return value

    region = get('build', 'region', 'GS865_REGION', args.region)
    section = 'debian.' + region
    require(section in cfg, f'Unknown region: {region}')
    suite = get('rootfs', 'suite', 'GS865_SUITE', args.suite)
    require(re.fullmatch(r'[a-z0-9][a-z0-9.-]*', suite), 'Invalid Debian suite')
    size = get('rootfs', 'image_size', 'GS865_IMAGE_SIZE', args.image_size)
    require(re.fullmatch(r'[1-9][0-9]{0,2}G', size) and 4 <= int(size[:-1]) <= 256,
            'Image size must be 4G to 256G')
    mirror = get(section, 'mirror', 'GS865_MIRROR', args.mirror)
    security = get(section, 'security_mirror', 'GS865_SECURITY_MIRROR', args.security_mirror)
    for url in (mirror, security):
        uri = urlsplit(url)
        require(uri.scheme in ('http', 'https') and uri.hostname and not uri.username
                and not re.search(r'[\s#?]', url), 'Expected an HTTP(S) Debian mirror URL')
    jobs = get('build', 'jobs', 'JOBS')
    require(jobs == 'auto' or re.fullmatch('[1-9][0-9]*', jobs), 'Invalid job count')
    cross = get('build', 'cross_compile', 'CROSS_COMPILE')
    require(re.fullmatch(r'[a-zA-Z0-9_/+.:-]+', cross), 'Invalid cross compiler prefix')
    linux = get('linux', 'repository', 'GS865_LINUX_REPO')
    require(linux.startswith(('/', 'https://', 'http://', 'file:///')), 'Expected a Linux URL or absolute path')
    return dict(region=region, suite=suite, image_size=size, mirror=mirror, security_mirror=security,
                jobs=jobs, cross_compile=cross, linux_repo=linux)


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    for opt in ('region', 'mirror', 'security-mirror', 'suite', 'image-size'):
        parser.add_argument('--' + opt)
    parser.add_argument('keys', nargs='*', help='print one value per requested key')
    args = parser.parse_args()
    values = settings(args)
    if args.keys:
        for key in args.keys:
            require(key in values, f'Unknown key: {key}')
            print(values[key])
    else:
        for key, value in values.items():
            print(f'{key}={value}')


if __name__ == '__main__':
    try:
        main()
    except (configparser.Error, OSError, ValueError) as error:
        sys.exit(f'Configuration error: {error}')
