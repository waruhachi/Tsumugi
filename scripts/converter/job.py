import json
import os


def load(arch, system='16', path='scripts/converter/libraries.json'):
    """The conversion job for one chip type and one library set: 16 is for iOS 16 and 17, 14 for iOS 14 and 15. Paths are relative to the project folder."""
    def read(name):
        return json.loads(open(name).read().replace('{arch}', arch).replace('{system}', system))

    job = read(path)
    extra = path.replace('.json', '-%s.json' % system)
    for key, value in read(extra).items() if os.path.exists(extra) else []:
        if isinstance(value, dict):
            job[key] = {**job.get(key, {}), **value}
        elif isinstance(value, list):
            job[key] = value + job.get(key, [])
        else:
            job[key] = value

    job['system'] = system
    job['arm64e'] = arch == 'arm64e'
    return job
