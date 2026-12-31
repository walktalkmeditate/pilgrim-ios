//
//  [FILENAME]
//
//  Pilgrim
//  Copyright (C) 2020 Tim Fraedrich <timfraedrich@icloud.com>
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

import WidgetKit
import SwiftUI

@main
struct PilgrimWidgetBundle: WidgetBundle {
    var body: some Widget {
        // Home Screen widget — satisfies App Store review's
        // Guideline 2.1(a) requirement that the Widget Extension
        // provide at least one installable entry in the widget
        // gallery. Also a quiet piece of daily presence.
        PilgrimHomeWidget()

        // Tonight's moon on the Lock Screen.
        PilgrimMoonWidget()

        // Lock Screen / Dynamic Island Live Activity for active walks.
        PilgrimWidgetLiveActivity()

        // One touch to where a walk begins.
        PilgrimWalkControl()
    }
}
