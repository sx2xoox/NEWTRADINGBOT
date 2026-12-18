--!strict
-- 숫자/돈 표시 유틸 (서버·클라이언트 공용)

local Format = {}

-- 1234567 -> "1,234,567"
function Format.Comma(n: number): string
	local negative = n < 0
	local s = tostring(math.floor(math.abs(n) + 0.5))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (if negative then "-" else "") .. out
end

-- 1234 -> "$1,234"
function Format.Money(n: number): string
	if n < 0 then
		return "-$" .. Format.Comma(-n)
	end
	return "$" .. Format.Comma(n)
end

-- 65 -> "01:05"
function Format.Clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", s // 60, s % 60)
end

return Format
