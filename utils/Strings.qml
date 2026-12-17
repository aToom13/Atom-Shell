pragma Singleton

import Quickshell

Singleton {
    property var _regexCache: ({})

    function testRegexList(filterList: list<string>, target: string): bool {
        const regexChecker = /^\^.*\$$/;
        for (const filter of filterList) {
            if (regexChecker.test(filter)) {
                let re = _regexCache[filter];
                if (re === undefined) {
                    try {
                        re = new RegExp(filter);
                    } catch (error) {
                        re = null;
                    }
                    _regexCache[filter] = re;
                }
                if (re?.test(target))
                    return true;
            } else {
                if (filter === target)
                    return true;
            }
        }
        return false;
    }
}
