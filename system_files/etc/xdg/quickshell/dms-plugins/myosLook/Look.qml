// More lines in the app menu, under what was found on this PC: the answer to a sum, and two places to look further.
// Nothing is sent anywhere until someone picks a line. The translations are made from words.txt when the image is built.
import QtQuick
import Quickshell
import qs.Common
import "sums.js" as Sums

Item {
    property var pluginService: null
    signal itemsChanged()

    function getItems(query) {
        const what = (query || "").trim();
        // The title above the lines comes from plugin.json, in English.
        const about = pluginService?.availablePlugins["myosLook"];
        if (about)
            about.name = I18n.trFor("myosLook", "Look further");
        if (what.length < 2)
            return [];
        const answer = Sums.answer(what, Qt.locale().decimalPoint);
        const sum = answer === "" ? [] : [{
            id: "myos-sum", name: "= " + answer, comment: I18n.trFor("myosLook", "Copies the answer"),
            icon: "material:calculate", place: "copy", what: answer
        }];
        // Nobody looks for a sum in the app store.
        const app = answer !== "" ? [] : [{
            id: "myos-app", name: I18n.trFor("myosLook", "Look for %1 in the app store").arg(what), comment: "",
            icon: "material:shopping_bag", place: "app", what: what
        }];
        return sum.concat(app, [{
            id: "myos-web", name: I18n.trFor("myosLook", "Search the web for %1").arg(what), comment: "",
            icon: "material:travel_explore", place: "web", what: what
        }]);
    }

    function executeItem(item) {
        Quickshell.execDetached(["/usr/libexec/myos/look-for", item.place, item.what]);
    }
}
