import QuartzCore

extension CALayer {

    /// Goes from what `key` is on screen to `value`, on the render server. With no `duration` it is there at once.
    func morph(
        _ key  : String,
        to value: Any,
        duration: CFTimeInterval,
        delay   : CFTimeInterval = 0,
        timing  : CAMediaTimingFunctionName = .easeInEaseOut
    ) {
        let shown = (presentation() ?? self).value(forKeyPath: key)
        let known = self.value(forKeyPath: key)
        setValue(value, forKeyPath: key)
        guard duration > 0, let shown else {
            removeAnimation(forKey: key)
            return
        }
        // Already on its way there, or there.
        guard (known as AnyObject?)?.isEqual(value) != true else { return }

        let move = CABasicAnimation(keyPath: key)
        move.fromValue      = shown
        move.toValue        = value
        move.duration       = duration
        move.timingFunction = CAMediaTimingFunction(name: timing)
        if delay > 0 {
            move.beginTime = convertTime(CACurrentMediaTime(), from: nil) + delay
            move.fillMode  = .backwards
        }
        add(move, forKey: key)
    }
}
